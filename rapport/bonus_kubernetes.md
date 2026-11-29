# Déploiement complémentaire avec Kubernetes

Déploiement complémentaire intégré au rapport final (annexes A à C).
La réussite a été confirmée globalement par l'auteur le 29 novembre 2026.
Les journaux et captures Kubernetes de son PC restent à joindre au dépôt ;
la présente description n'invente aucune sortie d'exécution.

## Objectif et choix

Le second déploiement reprend l'application et la base de la solution Docker
Compose. Kind est utilisé pour créer un cluster local sous Docker Desktop en
mode conteneurs Linux. Le fichier kind-config.yaml définit un nœud control-plane
avec Kubernetes 1.36.4 et un digest publié pour Kind 0.33.0.

## Architecture

```mermaid
flowchart TD
    B["Navigateur : localhost:8502"] --> F["Tunnel kubectl port-forward"]
    F --> S["Service streamlit : 8501"]
    S --> A["Deployment Streamlit"]
    A --> D["Service mongodb : 27017"]
    J["Job de préparation et d'import"] --> D
    D --> M["Deployment MongoDB"]
    M --> V["PVC mongodb-data"]
```

Les ressources applicatives sont isolées dans le namespace ai-jobs. Le Service
mongodb fournit un nom DNS stable malgré la recréation de son Pod. Le Service
Streamlit est exposé localement par un port-forward, solution adaptée au cluster
de développement. Le port 8502 évite un conflit avec la solution Compose sur 8501.

## Images et configuration

Les images Streamlit et d'import sont construites depuis les Dockerfiles existants
puis chargées dans Kind. La politique Never évite un téléchargement involontaire
de ces images locales depuis un registre public. Aucun changement de l'application
ou du script d'import n'est nécessaire.

Le Secret mongodb-credentials est créé depuis le fichier .env local par le script
PowerShell. Les valeurs ne sont pas stockées dans le dépôt. Chaque conteneur reçoit
uniquement les identifiants nécessaires à son rôle. Le script de création des
utilisateurs existant est injecté par la ConfigMap mongodb-init et exécuté par
l'image MongoDB lors de la première initialisation du stockage.

## Stockage et cycle de vie

MongoDB utilise un PVC de 1 GiB et une réplique. La stratégie Recreate évite un
remplacement progressif avec deux Pods MongoDB accédant au même répertoire.
Le PVC est conservé lors de la recréation du Pod. Dans Kind, le stockage reste
local au nœud : la suppression du cluster n'est pas assimilable à une simple
suppression de Pod et ne constitue pas un scénario de persistance validé.

Le Job import-ai-jobs exécute la préparation et l'import reproductible. Le script
de déploiement attend la disponibilité de MongoDB, puis la fin du Job avant de
démarrer Streamlit. Le Job peut être recréé pour vérifier l'absence de doublons.

## Disponibilité et validation

Les Deployments assurent le remplacement des Pods supprimés. Les sondes de
démarrage, disponibilité et vie distinguent l'initialisation des composants de
leur fonctionnement normal. La disponibilité HTTP de Streamlit est complétée par
une lecture authentifiée de MongoDB depuis son Pod.

La validation attendue comporte le contrôle des ressources, de l'import, des KPI,
des filtres, du réimport et des nouveaux UID après suppression des Pods. Pour la
persistance, l'import ne doit pas être relancé entre la suppression de MongoDB
et la lecture des 1 500 documents. La confirmation de l'auteur et l'état des preuves détaillées sont
consignés séparément dans tests_kubernetes.md.

## Limites

Une seule réplique est déployée par composant. La recréation d'un Pod n'élimine
pas l'interruption momentanée du service et ne fournit pas de haute disponibilité
multi-nœuds. Le déploiement reste destiné à une démonstration locale, conformément
au bonus du sujet Docker ; il ne correspond pas à un projet MicroK8s HA distinct.
