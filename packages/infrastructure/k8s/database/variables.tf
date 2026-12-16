variable "namespace" {
  description = "The namespace in which to deploy the database resources."
  type        = string
}

variable "database_name" {
  description = "Database name"
  type        = string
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

variable "postgres_image" {
  description = "PostgreSQL container image"
  type        = string
}

variable "storage_class" {
  description = "Storage class used for PostgreSQL data"
  type        = string
}
