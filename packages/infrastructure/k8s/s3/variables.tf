variable "namespace" {
  description = "The namespace in which to deploy the minio resources."
  type        = string
}

variable "username" {
  description = "Username to use for Minio"
  type        = string
  sensitive   = true
}

variable "password" {
  description = "Password to use for Minio"
  type        = string
  sensitive   = true
}

variable "bucket_name" {
  description = "Name of the S3 bucket"
  type        = string
}

variable "minio_image" {
  description = "MinIO server container image"
  type        = string
}

variable "pull_secret" {
  description = "Name of an existing registry pull secret"
  type        = string
  default     = null
}

variable "mc_image" {
  description = "MinIO client container image"
  type        = string
}

variable "storage_class" {
  description = "Storage class used for MinIO bucket data"
  type        = string
}
