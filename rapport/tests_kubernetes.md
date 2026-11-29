# Validation du bonus Kubernetes

Statut initial : À EXÉCUTER SUR LE PC WINDOWS.
Ce document ne constitue pas une preuve de réussite avant les tests réels.

Date des tests : à renseigner.
Commit testé : à renseigner avec git rev-parse HEAD.
Versions effectives Kind / kubectl / serveur : à relever.

| Test | Attendu | Preuve à conserver | Résultat observé |
|---|---|---|---|
| K1 Cluster | Nœud Ready | get nodes et kubectl version | À renseigner |
| K2 Ressources | Namespace, Deployments et Services présents | get pods,services,pvc,jobs | À renseigner |
| K3 Stockage | PVC mongodb-data Bound | get pvc | À renseigner |
| K4 Import | Job Completed et 1 500 documents conformes | logs du Job | À renseigner |
| K5 Connexion | Lecture authentifiée via DNS mongodb depuis Streamlit | Action Verify | À renseigner |
| K6 Web | Dashboard accessible sur localhost:8502 | Capture avec URL | À renseigner |
| K7 Filtres | France + Fully Remote = 26 offres | Capture des KPI | À renseigner |
| K8 Réimport | 0 insertion, 0 modification, total 1 500 | Action Reimport | À renseigner |
| K9 Résilience | Nouveau Pod Streamlit, UID différent, Ready | Action Resilience | À renseigner |
| K10 Persistance | Nouveau Pod MongoDB et données présentes sans réimport | Action Persistence | À renseigner |

Les sorties des scripts se trouvent dans les fichiers preuves_k8s_*.txt créés
avec Tee-Object. Ajouter les captures dans rapport/captures/ avec un nom explicite.
Ne jamais joindre .env ou les valeurs d'un Secret.

## Portée

Le cluster comporte un seul nœud et une réplique par composant. La résilience
testée est la recréation des Pods, pas une disponibilité sans interruption ni
une tolérance à la perte du nœud. Le PVC couvre la recréation d'un Pod MongoDB ;
il ne garantit pas la conservation des données après suppression du cluster Kind.
