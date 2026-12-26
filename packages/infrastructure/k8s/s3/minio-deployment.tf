resource "kubernetes_stateful_set_v1" "minio" {
  metadata {
    name      = "minio"
    namespace = var.namespace
    labels = {
      app = "minio"
    }
  }

  spec {
    service_name = kubernetes_service_v1.minio.metadata[0].name
    replicas     = 1

    selector {
      match_labels = {
        app = "minio"
      }
    }

    template {
      metadata {
        labels = {
          app = "minio"
        }
      }

      spec {
        dynamic "image_pull_secrets" {
          for_each = var.pull_secret[*]
          content {
            name = image_pull_secrets.value
          }
        }

        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          fs_group        = 1000
        }

        container {
          name  = "minio"
          image = var.minio_image
          args  = ["server", "/data"]

          resources {
            requests = {
              memory = "512Mi"
              cpu    = "500m"
            }
            limits = {
              memory = "2Gi"
            }
          }

          env {
            name  = "MINIO_ROOT_USER"
            value = var.username
          }

          env {
            name  = "MINIO_ROOT_PASSWORD"
            value = var.password
          }

          env {
            name  = "MINIO_CONSOLE_ADDRESS"
            value = ":9001"
          }

          env {
            name  = "BUCKET_NAME"
            value = var.bucket_name
          }

          port {
            container_port = 9000
          }

          port {
            container_port = 9001
          }

          volume_mount {
            name       = "minio-data"
            mount_path = "/data"
          }

          readiness_probe {
            http_get {
              path = "/minio/health/ready"
              port = 9000
            }
            initial_delay_seconds = 15
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }

          liveness_probe {
            http_get {
              path = "/minio/health/live"
              port = 9000
            }
            initial_delay_seconds = 15
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }
        }
      }
    }

    volume_claim_template {
      metadata {
        name = "minio-data"
      }

      spec {
        access_modes = ["ReadWriteOnce"]

        resources {
          requests = {
            storage = "20Gi"
          }
        }

        storage_class_name = var.storage_class
      }
    }
  }
}
