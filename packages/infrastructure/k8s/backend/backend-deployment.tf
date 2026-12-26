resource "kubernetes_deployment_v1" "backend" {
  metadata {
    name      = "hollybike-backend"
    namespace = var.namespace
  }
  spec {
    replicas = 1
    selector {
      match_labels = {
        app = "hollybike-backend"
      }
    }
    template {
      metadata {
        labels = {
          app                     = "hollybike-backend"
          "smtp.chbrx.com/client" = "hollybike"
        }
      }
      spec {
        container {
          security_context {
            run_as_non_root = true
            run_as_user     = 1000
          }

          resources {
            requests = {
              memory = "256Mi"
              cpu    = "250m"
            }
            limits = {
              memory = "512Mi"
            }
          }

          name              = "backend"
          image             = var.image
          image_pull_policy = "Always"

          dynamic "env" {
            for_each = toset(["SMTP_URL", "SMTP_PORT", "SMTP_SENDER", "SMTP_STARTTLS", "SMTP_CA_PEM"])
            content {
              name = env.value
              value_from {
                config_map_key_ref {
                  name     = "chbrx-smtp-hollybike"
                  key      = env.value
                  optional = true
                }
              }
            }
          }
          env {
            name  = "PUBLIC_WEB_ORIGIN"
            value = "https://${var.security_audience}"
          }
          env_from {
            secret_ref {
              # Release jobs can update the deployment without reading the Secret.
              name = local.backend_env_name
            }
          }

          liveness_probe {
            http_get {
              path = "/api"
              port = 8080
            }
            initial_delay_seconds = 5
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }

          readiness_probe {
            http_get {
              path = "/api"
              port = 8080
            }
            initial_delay_seconds = 5
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }

          port {
            container_port = 8080
          }
        }
      }
    }
  }
}
