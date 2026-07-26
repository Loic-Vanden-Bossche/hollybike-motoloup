variable "repository_name" {
  description = "GitHub repository name"
  type        = string
}

variable "image" {
  description = "Container image used by runner pods"
  type        = string
}

variable "chart_version" {
  description = "Version of the GitHub Actions runner scale-set Helm chart"
  type        = string
}

variable "github_config_secret" {
  description = "Existing ARC GitHub authentication secret"
  type        = string
}

variable "docker_secret_name" {
  description = "Existing image-pull secret in the runner namespace"
  type        = string
}
