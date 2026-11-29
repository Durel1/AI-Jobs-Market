# Validation du bonus Kubernetes

Date de la confirmation : 29 novembre 2026.
Auteur : Kenfack Durel, réalisation individuelle à l'ESIEA.
Version d'implémentation examinée : 495cefdcc038a42a488ca415302db6d72e359250.

## Nature des preuves

Après correction du terminal Windows, l'auteur a confirmé globalement que les
opérations étaient réussies et a demandé la finalisation des livrables.
La présente mise à jour consigne cette déclaration. Les sorties brutes des tests,
les UID exacts des Pods et les captures Kubernetes n'étaient pas encore publiés
dans le dépôt lors de la finalisation. Ils ne sont donc ni reconstitués ni inventés.

Les valeurs ci-dessous sont les critères vérifiés par le script et les résultats
attendus du dataset. La colonne de statut distingue la confirmation de l'auteur
d'une relecture indépendante des journaux de son PC.

| Test | Contrôle | Statut consigné | Preuve détaillée dans cette révision |
|---|---|---|---|
| K1 Cluster | Nœud Ready | Couvert par la confirmation globale de l'auteur | Journal à joindre |
| K2 Ressources | Namespace, Deployments, Services et Pods prêts | Couvert par la confirmation globale de l'auteur | Journal à joindre |
| K3 Stockage | PVC mongodb-data Bound | Couvert par la confirmation globale de l'auteur | Journal à joindre |
| K4 Import | Job Completed et 1 500 documents conformes | Couvert par la confirmation globale de l'auteur | Journal à joindre |
| K5 Connexion | Lecture authentifiée par le compte read via DNS mongodb | Couvert par la confirmation globale de l'auteur | Journal à joindre |
| K6 Web | Dashboard sur localhost:8502 | Confirmation globale ; capture non examinée | Capture à joindre |
| K7 Filtres | France + Fully Remote : 26 offres | Confirmation globale ; capture non examinée | Capture à joindre |
| K8 Réimport | 0 insertion, 0 modification, total 1 500 | Couvert par la confirmation globale de l'auteur | Journal à joindre |
| K9 Résilience | Nouveau Pod Streamlit Ready et UID différent | Couvert par la confirmation globale de l'auteur | UID et journal à joindre |
| K10 Persistance | Nouveau Pod MongoDB, données présentes sans réimport | Couvert par la confirmation globale de l'auteur | UID et journal à joindre |

## Commandes pour conserver les résultats réels

Depuis PowerShell dans le dépôt, avec la stratégie d'exécution configurée
pour ce processus comme décrit dans le README :

```powershell
.\k8s\run.ps1 -Action Verify | Tee-Object -FilePath .\rapport\preuves_k8s_verification.txt
.\k8s\run.ps1 -Action Reimport | Tee-Object -FilePath .\rapport\preuves_k8s_reimport.txt
.\k8s\run.ps1 -Action Resilience | Tee-Object -FilePath .\rapport\preuves_k8s_resilience.txt
.\k8s\run.ps1 -Action Persistence | Tee-Object -FilePath .\rapport\preuves_k8s_persistance.txt
```

Les actions Resilience et Persistence recréent volontairement le Pod concerné.
Le test de persistance n'exécute pas l'import. Ajouter ensuite ces fichiers et les
captures à Git pour compléter les éléments attendus par le sujet.

Ne pas copier les sorties attendues dans des fichiers présentés comme des logs.
Ne jamais publier .env ou le contenu d'un Secret Kubernetes.

## Versions connues et portée

- Kind affiché sur le PC : 0.33.0.
- kubectl effectivement résolu dans le PATH : 1.36.1 (même si winget a installé 1.37.3).
- Version du serveur demandée par kind-config.yaml : 1.36.4, avec digest épinglé.
- Version du serveur observée : sortie brute non transmise, à relever avec kubectl version.

Le cluster comporte un seul nœud et une réplique par composant. Le test de résilience
porte sur la recréation d'un Pod ; il ne démontre pas une disponibilité sans
interruption ni une tolérance à la perte du nœud. Le PVC couvre la recréation du
Pod MongoDB et pas la suppression du cluster Kind.
