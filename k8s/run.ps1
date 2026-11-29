[CmdletBinding()]
param(
    [ValidateSet('Deploy', 'Verify', 'Reimport', 'Resilience', 'Persistence')]
    [string]$Action = 'Deploy'
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Context = 'kind-ai-jobs'
$Namespace = 'ai-jobs'
$ManifestRoot = Join-Path $PSScriptRoot 'manifests'
$OriginalConsoleEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Console]::OutputEncoding

function Invoke-Tool {
    param([string]$Tool, [string[]]$Arguments)
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Echec de $Tool (code $LASTEXITCODE). Consulter la sortie precedente."
    }
}

function Invoke-Kube {
    param([string[]]$Arguments)
    Invoke-Tool -Tool 'kubectl' -Arguments (@('--context', $Context) + $Arguments)
}

function Get-KubeJson {
    param([string[]]$Arguments)
    $output = & kubectl --context $Context @Arguments
    if ($LASTEXITCODE -ne 0) { throw 'Echec de lecture Kubernetes.' }
    return (($output -join "`n") | ConvertFrom-Json)
}

function Read-ProjectEnv {
    $path = Join-Path $ProjectRoot '.env'
    if (-not (Test-Path $path)) {
        throw 'Creer .env depuis .env.example et remplacer les trois mots de passe.'
    }
    $values = @{}
    foreach ($line in (Get-Content -LiteralPath $path)) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }
        if ($trimmed -notmatch '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
            throw 'Format .env attendu : NOM=valeur, une variable par ligne.'
        }
        $name = $Matches[1]
        $value = $Matches[2].Trim()
        if ($value.Length -ge 2) {
            if (($value.StartsWith('"') -and $value.EndsWith('"')) -or
                ($value.StartsWith("'") -and $value.EndsWith("'"))) {
                $value = $value.Substring(1, $value.Length - 2)
            }
        }
        $values[$name] = $value
    }
    $required = @(
        'MONGO_ROOT_USERNAME', 'MONGO_ROOT_PASSWORD',
        'MONGO_APP_USERNAME', 'MONGO_APP_PASSWORD',
        'MONGO_IMPORT_USERNAME', 'MONGO_IMPORT_PASSWORD'
    )
    $result = @{}
    foreach ($name in $required) {
        if (-not $values.ContainsKey($name) -or -not $values[$name]) {
            throw "Variable manquante ou vide dans .env : $name"
        }
        if ($name.EndsWith('_PASSWORD') -and $values[$name].StartsWith('change_me')) {
            throw "Remplacer le mot de passe d'exemple : $name"
        }
        $result[$name] = $values[$name]
    }
    if ($result['MONGO_APP_USERNAME'] -eq $result['MONGO_IMPORT_USERNAME']) {
        throw 'Les comptes de lecture et import doivent etre distincts.'
    }
    return $result
}

function Set-LocalCredentials {
    param([hashtable]$Values)
    # Le manifeste du Secret passe par stdin, sans fichier ni mot de passe affiche.
    $encoded = @{}
    foreach ($key in $Values.Keys) {
        $encoded[$key] = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Values[$key]))
    }
    $secret = @{
        apiVersion = 'v1'; kind = 'Secret'; type = 'Opaque'
        metadata = @{name = 'mongodb-credentials'; namespace = $Namespace}
        data = $encoded
    }
    $secret | ConvertTo-Json -Depth 8 -Compress |
        & kubectl --context $Context apply --server-side --field-manager=ai-jobs-local -f -
    if ($LASTEXITCODE -ne 0) { throw 'Impossible de creer le Secret.' }
}

function Invoke-Import {
    Invoke-Kube -Arguments @('-n', $Namespace, 'delete', 'job', 'import-ai-jobs', '--ignore-not-found=true', '--wait=true')
    Invoke-Kube -Arguments @('apply', '-f', (Join-Path $ManifestRoot '20-import-job.yaml'))
    try {
        Invoke-Kube -Arguments @('-n', $Namespace, 'wait', '--for=condition=complete', 'job/import-ai-jobs', '--timeout=650s')
    } finally {
        # Afficher les preuves d'import, y compris en cas d'echec du Job.
        & kubectl --context $Context -n $Namespace logs job/import-ai-jobs --all-containers=true
    }
}

function Get-DatabaseSummary {
    # Les identifiants sont lus dans le Pod applicatif, pas dans la commande.
    $python = @'
import json, os
from statistics import mean, median
from pymongo import MongoClient
client = MongoClient(host=os.environ['MONGO_HOST'], port=27017, username=os.environ['MONGO_USERNAME'], password=os.environ['MONGO_PASSWORD'], authSource=os.environ['MONGO_DATABASE'], serverSelectionTimeoutMS=15000)
rows = list(client[os.environ['MONGO_DATABASE']]['jobs'].find({}, {'_id': 0}))
salary = [row['annual_salary_usd'] for row in rows]
remote = [row for row in rows if row['country'] == 'France' and row['remote_work'] == 'Fully Remote']
summary = {'total': len(rows), 'moyenne': mean(salary) if salary else None, 'mediane': median(salary) if salary else None, 'demande': mean(row['demand_score'] for row in rows) if rows else None, 'salary_outside_range': sum(row['salary_outside_range'] for row in rows), 'experience_mismatch': sum(row['experience_mismatch'] for row in rows), 'france_remote': len(remote)}
print(json.dumps(summary))
client.close()
'@
    return Get-KubeJson -Arguments @('-n', $Namespace, 'exec', 'deployment/streamlit', '--', 'python', '-c', $python)
}

function Assert-Database {
    $summary = Get-DatabaseSummary
    Write-Output ($summary | ConvertTo-Json -Compress)
    if ($summary.total -ne 1500 -or $summary.mediane -ne 180000 -or
        [math]::Abs($summary.moyenne - 194892) -gt 0.01 -or
        [math]::Abs($summary.demande - 87.5233333333) -gt 0.0001 -or
        $summary.salary_outside_range -ne 288 -or
        $summary.experience_mismatch -ne 1099 -or $summary.france_remote -ne 26) {
        throw 'Les donnees lues depuis le Pod applicatif ne correspondent pas au dataset attendu.'
    }
    Write-Output 'OK : lecture authentifiee depuis le Pod Streamlit, DNS mongodb et valeurs de reference.'
}

function Test-PodReplacement {
    param([string]$App)
    $pods = Get-KubeJson -Arguments @('-n', $Namespace, 'get', 'pods', '-l', "app=$App", '-o', 'json')
    $items = @($pods.items)
    if ($items.Count -ne 1) { throw "Un seul Pod $App est attendu pour ce test." }
    $old = $items[0]
    Write-Output "Ancien Pod : $($old.metadata.name), UID $($old.metadata.uid)"
    Invoke-Kube -Arguments @('-n', $Namespace, 'delete', 'pod', $old.metadata.name, '--wait=true')
    $deadline = (Get-Date).AddMinutes(6)
    do {
        $pods = Get-KubeJson -Arguments @('-n', $Namespace, 'get', 'pods', '-l', "app=$App", '-o', 'json')
        foreach ($pod in $pods.items) {
            $ready = @($pod.status.conditions | Where-Object { $_.type -eq 'Ready' -and $_.status -eq 'True' })
            if ($pod.metadata.uid -ne $old.metadata.uid -and $ready.Count -gt 0) {
                Write-Output "Nouveau Pod : $($pod.metadata.name), UID $($pod.metadata.uid), Ready"
                Assert-Database
                return
            }
        }
        Start-Sleep -Seconds 3
    } while ((Get-Date) -lt $deadline)
    throw "Le remplacement du Pod $App n'a pas abouti dans le delai."
}

Push-Location -LiteralPath $ProjectRoot
try {
    foreach ($tool in @('docker', 'kind', 'kubectl')) {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Outil absent : $tool" }
    }

    switch ($Action) {
        'Deploy' {
            $values = Read-ProjectEnv
            Invoke-Tool -Tool 'docker' -Arguments @('info', '--format', '{{.OSType}}')
            $clusters = & kind get clusters
            if ($LASTEXITCODE -ne 0) { throw 'Impossible de lister les clusters Kind.' }
            if (@($clusters) -notcontains 'ai-jobs') {
                Invoke-Tool -Tool 'kind' -Arguments @('create', 'cluster', '--name', 'ai-jobs', '--config', (Join-Path $PSScriptRoot 'kind-config.yaml'), '--wait', '180s')
            }
            Invoke-Kube -Arguments @('wait', '--for=condition=Ready', 'nodes', '--all', '--timeout=180s')
            Invoke-Kube -Arguments @('get', 'nodes', '-o', 'wide')
            Invoke-Kube -Arguments @('get', 'storageclass', 'standard')
            Invoke-Tool -Tool 'docker' -Arguments @('build', '-t', 'ai-jobs-streamlit:bonus-v1', '-f', 'app/Dockerfile', '.')
            Invoke-Tool -Tool 'docker' -Arguments @('build', '-t', 'ai-jobs-import:bonus-v1', '-f', 'database/Dockerfile.import', '.')
            Invoke-Tool -Tool 'kind' -Arguments @('load', 'docker-image', 'ai-jobs-streamlit:bonus-v1', 'ai-jobs-import:bonus-v1', '--name', 'ai-jobs')
            Invoke-Kube -Arguments @('apply', '-f', (Join-Path $ManifestRoot '00-namespace.yaml'))
            Set-LocalCredentials -Values $values
            $init = & kubectl --context $Context -n $Namespace create configmap mongodb-init '--from-file=01-create-users.js=database/scripts_initialisation/01-create-users.js' --dry-run=client -o yaml
            if ($LASTEXITCODE -ne 0) { throw 'Generation de la ConfigMap impossible.' }
            $init | & kubectl --context $Context apply -f -
            if ($LASTEXITCODE -ne 0) { throw 'Creation de la ConfigMap impossible.' }
            foreach ($file in @('10-db-pvc.yaml', '12-db-service.yaml', '11-db-deployment.yaml')) {
                Invoke-Kube -Arguments @('apply', '-f', (Join-Path $ManifestRoot $file))
            }
            Invoke-Kube -Arguments @('-n', $Namespace, 'rollout', 'status', 'deployment/mongodb', '--timeout=420s')
            Invoke-Kube -Arguments @('-n', $Namespace, 'get', 'pvc')
            Invoke-Import
            foreach ($file in @('31-app-service.yaml', '30-app-deployment.yaml')) {
                Invoke-Kube -Arguments @('apply', '-f', (Join-Path $ManifestRoot $file))
            }
            Invoke-Kube -Arguments @('-n', $Namespace, 'rollout', 'restart', 'deployment/streamlit')
            Invoke-Kube -Arguments @('-n', $Namespace, 'rollout', 'status', 'deployment/streamlit', '--timeout=420s')
            Assert-Database
            Write-Output 'Deploiement termine. Ouvrir un autre terminal pour le port-forward indique dans k8s/README.md.'
        }
        'Verify' {
            Invoke-Kube -Arguments @('get', 'nodes', '-o', 'wide')
            Invoke-Kube -Arguments @('-n', $Namespace, 'get', 'pods', '-o', 'wide')
            Invoke-Kube -Arguments @('-n', $Namespace, 'get', 'services')
            Invoke-Kube -Arguments @('-n', $Namespace, 'get', 'pvc')
            Invoke-Kube -Arguments @('-n', $Namespace, 'logs', 'job/import-ai-jobs')
            Assert-Database
        }
        'Reimport' {
            Invoke-Import
            Assert-Database
        }
        'Resilience' {
            Assert-Database
            Test-PodReplacement -App 'streamlit'
        }
        'Persistence' {
            Assert-Database
            Test-PodReplacement -App 'mongodb'
        }
    }
} finally {
    Pop-Location
    [Console]::OutputEncoding = $OriginalConsoleEncoding
}
