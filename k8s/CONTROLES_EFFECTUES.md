# Contrôles effectués sur le complément

- Les huit fichiers YAML sont lisibles et leurs références sont cohérentes.
- Les sélecteurs des Services et Deployments et les ports nommés correspondent.
- Les clés du Secret et les noms des ConfigMaps/PVC sont cohérents avec le script.
- L'image du nœud est épinglée par digest de la version officielle Kind 0.33.0.
- Le Python embarqué pour lire les données est syntaxiquement valide.
- Les cinq actions du script et les références aux manifestes sont présentes.
- Le test de persistance ne lance pas l'import.
- L'archive ne contient ni .env ni valeurs de secrets.

Limite : absence de Docker, kubectl et PowerShell dans l'environnement de préparation.
Les scripts PowerShell n'ont donc pas été exécutés et les manifestes n'ont pas été
validés par un serveur Kubernetes. Les tests d'intégration et la vérification du
dashboard doivent être réalisés sur le PC Windows avant de déclarer le bonus terminé.


## État après confirmation de l'auteur

Le 29 novembre 2026, l'auteur a confirmé globalement la réussite et demandé
la finalisation. Cette déclaration est consignée dans rapport/tests_kubernetes.md.
Les journaux et captures Kubernetes ne sont pas encore versionnés : aucun
résultat chiffré observé, UID de Pod ou capture n'a été fabriqué pour les remplacer.
