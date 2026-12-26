variable "frontend_image" {
  description = "Docker image for the frontend"
  type        = string
}

variable "backend_image" {
  description = "Docker image for the backend"
  type        = string
}
variable "database_name" {
  description = "Database name"
  type        = string
  default     = "hollybike"
}

variable "database_username" {
  description = "Database username"
  type        = string
  sensitive   = true
}

variable "database_password" {
  description = "Database password"
  type        = string
  sensitive   = true
}

variable "database_storage_class" {
  description = "Storage class used for PostgreSQL data"
  type        = string
  default     = "local-path"
}

variable "postgres_image" {
  description = "PostgreSQL container image"
  type        = string
  default     = "postgres:17.12-alpine"
}


variable "security_realm" {
  description = "Security realm"
  type        = string
  default     = "hollybike-auth"
}

variable "security_secret" {
  description = "Security secret"
  type        = string
  sensitive   = true
}

variable "firebase_admin_credentials_json" {
  description = "Firebase Admin credentials JSON"
  type        = string
  sensitive   = true
  default     = ""
}

variable "storage_s3_bucket_name" {
  description = "S3 bucket name"
  type        = string
  default     = "hollybike"
}

variable "storage_s3_password" {
  description = "S3 password"
  type        = string
  sensitive   = true
}

variable "storage_s3_username" {
  description = "S3 username"
  type        = string
  sensitive   = true
}

variable "storage_s3_storage_class" {
  description = "Storage class used for MinIO bucket data"
  type        = string
  default     = "local-path-hdd2"
}

variable "minio_image" {
  description = "Optional MinIO image override, preferably the registry digest from the MinIO workflow."
  type        = string
  default     = null
}

variable "minio_image_pull_secret" {
  description = "Existing registry pull secret in the application namespace for private MinIO images"
  type        = string
  default     = null
}

variable "minio_mc_image" {
  description = "MinIO client container image"
  type        = string
  default     = "minio/mc:RELEASE.2025-08-13T08-35-41Z"
}

variable "kubeconfig_path" {
  description = "Path to kubeconfig file"
  type        = string
  default     = "~/.kube/config"
}

variable "base_domain" {
  description = "Base domain for the application"
  type        = string
  default     = "chbrx.com"
}

variable "backend_subdomain" {
  description = "Backend subdomain"
  type        = string
  default     = "api.hollybike"
}

variable "frontend_subdomain" {
  description = "Frontend subdomain"
  type        = string
  default     = "hollybike"
}

variable "repository_name" {
  description = "GitHub repository name"
  type        = string
}

variable "action_runner_image" {
  description = "Container image used by GitHub Actions runner pods"
  type        = string
  default     = "ghcr.io/actions/actions-runner:2.339.1"
}

variable "action_runner_chart_version" {
  description = "Override the runner chart version. The current chart stays in use until an external ARC controller is specified."
  type        = string
  default     = null
}

variable "action_runner_controller" {
  description = "External ARC controller Deployment to verify before migrating the runner scale set"
  type = object({
    namespace = string
    name      = string
  })
  default = null
}

variable "action_runner_github_config_secret" {
  description = "Existing ARC GitHub authentication secret in the actions-runner namespace"
  type        = string
  default     = "chbrx-runner-gha-rs-github-secret"
}

variable "action_runner_docker_secret" {
  description = "Existing image-pull secret in the actions-runner namespace"
  type        = string
  default     = "ghcr-creds"
}
