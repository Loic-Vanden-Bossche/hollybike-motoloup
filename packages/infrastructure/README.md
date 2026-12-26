# Stockage et runners de HollyBike

## MinIO

Compose, les tests du backend et le workflow manuel **MinIO image** utilisent le [même Dockerfile](minio/Dockerfile). Il compile la [version du 15 octobre 2025](https://github.com/minio/minio/releases/tag/RELEASE.2025-10-15T17-29-55Z) qui corrige [GHSA-jjjj-jwhf-8rgr](https://github.com/minio/minio/security/advisories/GHSA-jjjj-jwhf-8rgr). La [source exacte sous licence AGPL](https://github.com/minio/minio/tree/9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a) et son empreinte sont fixées dans le Dockerfile. Le premier build télécharge les modules Go.

Depuis la racine du dépôt, ces commandes testent la version, l’utilisateur et les deux sondes Kubernetes dans un conteneur temporaire sans accès réseau externe.

```sh
docker compose build minio
sh packages/infrastructure/minio/check.sh hollybike/minio:RELEASE.2025-10-15T17-29-55Z
```

Le workflow manuel vérifie l’image sans la publier par défaut. Pour préparer une installation Kubernetes, publier d’abord depuis `main` avec l’option `publish`, puis renseigner `minio_image` avec la référence complète par digest fournie dans le résumé. Sans surcharge, Terraform utilise le tag `ghcr.io/<propriétaire>/<dépôt>-minio:RELEASE.2025-10-15T17-29-55Z` en minuscules pour le chemin du dépôt. Pour un registre privé, indiquer dans `minio_image_pull_secret` le nom d’un secret de lecture déjà présent dans le namespace de l’application.

Avant le premier plan complet, vérifier que les nœuds peuvent récupérer l’image, sauvegarder les données et tester une restauration sur un stockage isolé accessible à l’UID et au groupe 1000. La livraison habituelle de l’application ne publie pas cette image.

## PostgreSQL sur Amazon RDS

Le module [AWS Storage](aws/storage/rds.tf) interroge le catalogue de la région du fournisseur AWS (`eu-west-3` par défaut). Il demande le [dernier correctif disponible](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/data-sources/rds_engine_version) de la famille `postgres14` et vérifie que [cette version exacte est proposée](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/data-sources/rds_orderable_db_instance) pour une instance `db.t3.micro` en VPC avec stockage `gp2`. Le plan nécessite les droits de lecture `rds:DescribeDBEngineVersions` et `rds:DescribeOrderableDBInstanceOptions`.

Si la région ne propose pas encore ce correctif pour cette classe, le plan s’arrête. Avant toute intervention, vérifier la version réelle de la base, la cible de mise à jour et la fenêtre de maintenance. Le [support standard de la branche 14](https://docs.aws.amazon.com/AmazonRDS/latest/PostgreSQLReleaseNotes/postgresql-release-calendar.html) prend fin le 28 février 2027. Une migration majeure demande une opération distincte.

La configuration existante conserve 10 Gio. Une nouvelle instance PostgreSQL sur `gp2` exige [au moins 20 Gio](https://docs.aws.amazon.com/AmazonRDS/latest/APIReference/API_CreateDBInstance.html). Dimensionner séparément le stockage avant une création.

## Contrôleur ARC externe

Le module [action-runners](k8s/action-runners/controller.tf) gère le groupe de runners. Le contrôleur et ses définitions de ressources personnalisées (CRD) restent sous la responsabilité de l’équipe qui exploite le cluster. Sans configuration supplémentaire, le chart conserve la version 0.14.2 et la découverte Helm existante.

Pour passer à [ARC 0.15.1](https://github.com/actions/actions-runner-controller/releases/tag/gha-runner-scale-set-0.15.1), coordonner une fenêtre de maintenance avec cette équipe et tester la migration sur un environnement dédié. La [procédure de GitHub](https://docs.github.com/en/actions/how-tos/manage-runners/use-actions-runner-controller/deploy-runner-scale-sets#upgrading-arc) couvre les groupes de runners, le contrôleur et les CRD. Prévoir un moyen d’exécution indépendant des runners concernés. Le workflow de livraison de l’application cible uniquement les déploiements du frontend et du backend.

Après la mise à niveau externe, renseigner durablement le nom et le namespace du **Deployment** du contrôleur dans les variables du projet `k8s`. Exemple avec des valeurs fictives à remplacer.

```hcl
action_runner_controller = {
  namespace = "arc-system"
  name      = "arc-controller"
}
```

Le module sélectionne alors la version 0.15.1 et vérifie le Deployment nommé par une lecture Kubernetes (`get` sur `deployments.apps`). Le label de version et le tag de l’image du conteneur `manager` doivent correspondre au chart. Le contrôleur doit surveiller `actions-runner` et avoir terminé son déploiement. Helm reçoit explicitement son compte de service. Si une ancienne valeur `action_runner_chart_version` a été définie, retirer cette surcharge ou l’aligner sur le contrôleur. Toute version différente de 0.14.2 exige un contrôleur vérifiable.

Contrôler le plan complet avant la mise en service. Vérifier ensuite qu’un travail de test peut obtenir un runner et se terminer. Conserver les coordonnées du Deployment lors des plans suivants. Le retrait de ces coordonnées rétablirait la sélection historique.

## Tests locaux

Dans une copie isolée de chaque sous-module (`aws/storage`, `k8s/action-runners`), utiliser le verrou Terraform du projet parent pour réutiliser ses versions de fournisseurs. Avec Terraform 1.17.3, les suites utilisent des [fournisseurs simulés](https://developer.hashicorp.com/terraform/language/tests/mocking) et exécutent uniquement des plans.

```sh
terraform init -backend=false -input=false
terraform validate
terraform test
```
