# Bonus Kubernetes - AI Jobs Market

Complément au projet Docker Compose du dépôt Durel1/AI-Jobs-Market.
Les Dockerfiles, scripts Python et sources Streamlit existants sont réutilisés.
Ce dossier s'ajoute à la racine du dépôt ; il ne remplace pas la solution Compose.

## État de validation

Implémentation ajoutée dans le commit 495cefd. La réussite a été confirmée
globalement par l'auteur le 29 novembre 2026. Les journaux et captures Kubernetes
de son PC restent à joindre ; voir [le suivi des tests](../rapport/tests_kubernetes.md).
Les contrôles statiques ne sont pas présentés comme une exécution de Kubernetes
dans l'environnement de rédaction.

## Prérequis

- Docker Desktop démarré en mode Linux.
- Kind 0.33.0 ; kubectl 1.36.x ou version compatible.
- PowerShell 5.1 ou supérieur et accès Internet pour les images/dépendances.
- Projet dans un chemin assez court, de préférence C:\dev\AI-Jobs-Market.
- Sources existantes : app/, data/, database/, scripts/, .dockerignore.
- .env à la racine, créé depuis .env.example avec trois mots de passe locaux.

La configuration choisit Kubernetes 1.36.4, avec le digest publié pour Kind
0.33.0. Elle convient au client kubectl 1.36.1 effectivement trouvé dans le PATH.
Il n'est pas nécessaire d'activer le cluster Kubernetes intégré de Docker Desktop.

Le fichier .env doit employer une ligne NOM=valeur par variable. Les guillemets
extérieurs simples ou doubles sont acceptés. Le script ne réalise ni expansion
de variables, ni valeurs multilignes, ni retrait des commentaires de fin de ligne.
Les secrets sont transmis au cluster par stdin, sans manifeste de secrets local.
Base64 est un encodage, pas un chiffrement ; les secrets ne doivent pas être publiés.

## Architecture et fichiers

| Fichier ou ressource | Rôle |
|---|---|
| kind-config.yaml | Un nœud control-plane, Kubernetes 1.36.4 |
| manifests/00-namespace.yaml | Namespace ai-jobs |
| manifests/10-db-pvc.yaml | PVC mongodb-data, 1 GiB, StorageClass standard |
| manifests/11-db-deployment.yaml | MongoDB, une réplique, stratégie Recreate |
| manifests/12-db-service.yaml | Nom DNS interne mongodb, port 27017 |
| manifests/20-import-job.yaml | Préparation et import ponctuels |
| manifests/30-app-deployment.yaml | Interface Streamlit, une réplique |
| manifests/31-app-service.yaml | Service interne Streamlit, port 8501 |
| run.ps1 | Création, déploiement et vérifications |
| Secret mongodb-credentials | Créé depuis .env par le script |
| ConfigMap mongodb-init | Créée depuis le script d'initialisation existant |

Le script réutilise database/scripts_initialisation/01-create-users.js pour créer
les comptes read et readWrite. Le compte administrateur sert à initialiser MongoDB.
Le conteneur Streamlit ne reçoit que les identifiants de lecture ; le Job ne reçoit
que ceux d'import. Les images locales sont chargées dans Kind ; imagePullPolicy:
Never évite de les chercher dans un registre distant.

Les manifestes sont rangés dans manifests/ pour ne pas confondre la configuration
Kind avec des ressources applicatives. La création du Secret et de la ConfigMap
précède le déploiement. Le script attend MongoDB avant de démarrer l'import, puis
attend la fin du Job avant de déployer l'interface.

Les sondes TCP MongoDB ciblent l'adresse du Pod : le serveur temporaire utilisé
pour l'initialisation, lié à localhost, n'est donc pas considéré comme prêt.
Les sondes HTTP Streamlit vérifient le serveur Web ; la commande Verify vérifie
séparément les identifiants, le DNS et les données.

## 1. Déployer

Depuis CMD/Cmder, ouvrir d'abord une session PowerShell :

```bat
powershell -NoProfile -ExecutionPolicy Bypass
```

Le prompt doit commencer par PS. Toute la ligne contenant un pipeline vers
Tee-Object doit être interprétée par PowerShell. Dans ce terminal à la racine du dépôt :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\run.ps1 -Action Deploy
```

Le contournement de la stratégie d'exécution concerne uniquement ce processus.
Si Windows a marqué le ZIP comme téléchargé, débloquer les scripts de ce dossier
de confiance avec Unblock-File avant de les lancer.

Le script :

1. vérifie la configuration locale ;
2. crée le cluster ai-jobs s'il n'existe pas ;
3. vérifie le nœud et la StorageClass standard ;
4. construit ai-jobs-streamlit:bonus-v1 et ai-jobs-import:bonus-v1 ;
5. charge les images dans Kind ;
6. crée namespace, Secret, ConfigMap, PVC et MongoDB ;
7. lance le Job d'import et affiche ses logs ;
8. démarre Streamlit ;
9. lit réellement MongoDB depuis le Pod Streamlit avec le compte read.

Au premier import sur PVC vide, le résultat attendu est 1 500 insertions puis
1 500 documents conformes. Le script peut être relancé : le PVC est conservé,
le Job précédent est remplacé et les offres sont réimportées sans doublon.
Changer le mot de passe dans .env ne change pas les comptes d'un PVC déjà initialisé.
Conserver les identifiants existants ou mettre à jour les comptes en base avant
d'utiliser de nouveaux identifiants. Le script ne supprime pas le PVC pour contourner
une erreur d'authentification.

## 2. Vérifier et enregistrer les preuves

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\run.ps1 -Action Verify | Tee-Object -FilePath .\rapport\preuves_k8s_verification.txt
```

Résultats attendus : nœud Ready, Pods MongoDB/Streamlit Running et prêts,
Job import-ai-jobs Completed et PVC Bound. Le résumé de lecture doit indiquer :

```text
total = 1500
moyenne = 194892
mediane = 180000
demande = 87.5233333333 environ
salary_outside_range = 288
experience_mismatch = 1099
france_remote = 26
```

## 3. Réimport sans doublons

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\run.ps1 -Action Reimport | Tee-Object -FilePath .\rapport\preuves_k8s_reimport.txt
```

Sans modification du dataset : 0 insertion, 1 500 documents trouvés,
0 modification, total 1 500 et vérification de contenu réussie.

## 4. Résilience du Pod applicatif

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\run.ps1 -Action Resilience | Tee-Object -FilePath .\rapport\preuves_k8s_resilience.txt
```

Le script note le nom et l'UID du Pod Streamlit, supprime ce Pod et attend un
nouveau Pod Ready dont l'UID est différent. Il vérifie ensuite les données.
Le Deployment assure la recréation du Pod ; ce test n'est pas une preuve de
haute disponibilité continue, car une seule réplique est utilisée.

## 5. Persistance après recréation du Pod MongoDB

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\k8s\run.ps1 -Action Persistence | Tee-Object -FilePath .\rapport\preuves_k8s_persistance.txt
```

Le script compare les UID avant/après suppression du Pod MongoDB, attend sa
recréation et relit les données depuis Streamlit. Aucun Job d'import n'est lancé
par ce test. Retrouver 1 500 documents démontre la réutilisation du PVC.

Le stockage standard de Kind est local au nœud. Ce test couvre la suppression
de Pods, pas la suppression du cluster. Supprimer le namespace supprime aussi
son PVC ; supprimer le cluster peut supprimer son stockage. Ne pas le faire
avant d'avoir recueilli les preuves nécessaires.

## 6. Ouvrir l'interface

Après les tests, ouvrir un terminal supplémentaire et le laisser actif :

```powershell
kubectl --context kind-ai-jobs -n ai-jobs port-forward service/streamlit 8502:8501 --address 127.0.0.1
```

Ouvrir http://localhost:8502. Le port 8502 permet à Compose de rester sur 8501.
Après la suppression d'un Pod Streamlit, le port-forward peut s'arrêter : relancer
la commande après le test de résilience. Ctrl+C ferme seulement le tunnel local.

Contrôler le dashboard sans filtre, puis France + Fully Remote (26 offres).
Enregistrer une capture avec l'URL 8502 et une autre montrant get pods/services/pvc.
Compléter rapport/tests_kubernetes.md avec les résultats observés.

## Diagnostic

Toutes les commandes ciblent explicitement kind-ai-jobs :

```powershell
kubectl --context kind-ai-jobs -n ai-jobs get pods,services,pvc,jobs
kubectl --context kind-ai-jobs -n ai-jobs describe deployment mongodb
kubectl --context kind-ai-jobs -n ai-jobs logs deployment/mongodb --tail=60
kubectl --context kind-ai-jobs -n ai-jobs logs job/import-ai-jobs
kubectl --context kind-ai-jobs -n ai-jobs logs deployment/streamlit --tail=60
kubectl --context kind-ai-jobs -n ai-jobs get events --sort-by=.metadata.creationTimestamp
```

- ErrImageNeverPull : vérifier les builds et kind load docker-image.
- PVC Pending : vérifier la StorageClass standard et les événements du Pod.
- Authentication failed : les paramètres .env doivent correspondre aux comptes
  déjà initialisés dans le PVC ; ne pas exposer les secrets en partageant les logs.
- Un Pod Pending peut indiquer des ressources Docker insuffisantes : vérifier
  les événements et les ressources allouées dans Docker Desktop.

Ne pas publier la sortie de kubectl get secret -o yaml : elle contient les valeurs encodées.

## Arrêt et reprise

Pour fermer l'accès Web, arrêter le port-forward avec Ctrl+C ; le cluster reste actif.
Pour interrompre temporairement les composants en conservant le PVC :

```powershell
kubectl --context kind-ai-jobs -n ai-jobs scale deployment/streamlit --replicas=0
kubectl --context kind-ai-jobs -n ai-jobs scale deployment/mongodb --replicas=0
```

Pour reprendre, remettre mongodb à 1, attendre son rollout, puis remettre streamlit à 1 :

```powershell
kubectl --context kind-ai-jobs -n ai-jobs scale deployment/mongodb --replicas=1
kubectl --context kind-ai-jobs -n ai-jobs rollout status deployment/mongodb --timeout=420s
kubectl --context kind-ai-jobs -n ai-jobs scale deployment/streamlit --replicas=1
kubectl --context kind-ai-jobs -n ai-jobs rollout status deployment/streamlit --timeout=420s
```

## Références officielles

- https://github.com/kubernetes-sigs/kind/releases/tag/v0.33.0
- https://kind.sigs.k8s.io/docs/user/quick-start/
- https://kubernetes.io/docs/concepts/workloads/controllers/deployment/
- https://kubernetes.io/docs/concepts/workloads/controllers/job/
- https://kubernetes.io/docs/concepts/storage/persistent-volumes/
- https://kubernetes.io/docs/concepts/configuration/secret/
- https://kubernetes.io/docs/tasks/access-application-cluster/port-forward-access-application-cluster/
