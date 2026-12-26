module "frontend" {
  source = "./frontend"

  namespace = kubernetes_namespace_v1.hollybike.metadata[0].name
  image     = lower(var.frontend_image)
  domain    = "${var.frontend_subdomain}.${var.base_domain}"
}

module "backend" {
  source = "./backend"

  namespace                       = kubernetes_namespace_v1.hollybike.metadata[0].name
  image                           = lower(var.backend_image)
  domain                          = "${var.backend_subdomain}.${var.base_domain}"
  database_url                    = module.database.url
  database_username               = var.database_username
  database_password               = var.database_password
  security_audience               = "${var.frontend_subdomain}.${var.base_domain}"
  security_realm                  = var.security_realm
  security_secret                 = var.security_secret
  firebase_admin_credentials_json = var.firebase_admin_credentials_json
  storage_s3_bucket_name          = var.storage_s3_bucket_name
  storage_s3_password             = var.storage_s3_password
  storage_s3_url                  = module.s3.url
  storage_s3_username             = var.storage_s3_username
}

module "database" {
  source = "./database"

  namespace         = kubernetes_namespace_v1.hollybike.metadata[0].name
  database_username = var.database_username
  database_password = var.database_password
  database_name     = var.database_name
  postgres_image    = var.postgres_image
  storage_class     = var.database_storage_class
}

module "s3" {
  source = "./s3"

  namespace     = kubernetes_namespace_v1.hollybike.metadata[0].name
  username      = var.storage_s3_username
  password      = var.storage_s3_password
  bucket_name   = var.storage_s3_bucket_name
  minio_image   = coalesce(var.minio_image, "ghcr.io/${lower(var.repository_name)}-minio:RELEASE.2025-10-15T17-29-55Z")
  pull_secret   = var.minio_image_pull_secret
  mc_image      = var.minio_mc_image
  storage_class = var.storage_s3_storage_class
}

module "action_runners" {
  source = "./action-runners"

  repository_name      = var.repository_name
  image                = var.action_runner_image
  chart_version        = var.action_runner_chart_version
  controller           = var.action_runner_controller
  github_config_secret = var.action_runner_github_config_secret
  docker_secret_name   = var.action_runner_docker_secret
}
