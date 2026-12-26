mock_provider "kubernetes" {}
mock_provider "helm" {}

run "smtp" {
  command = plan
  module { source = "./backend" }
  variables {
    namespace              = "hollybike"
    image                  = "test.invalid/backend"
    database_url           = "test"
    database_username      = "test"
    database_password      = "test"
    security_audience      = "hollybike.chbrx.com"
    security_realm         = "test"
    security_secret        = "test"
    storage_s3_bucket_name = "test"
    storage_s3_password    = "test"
    storage_s3_username    = "test"
    storage_s3_url         = "test"
    domain                 = "api.hollybike.chbrx.com"
  }
  assert {
    condition = kubernetes_deployment_v1.backend.spec[0].template[0].metadata[0].labels["smtp.chbrx.com/client"] == "hollybike" && toset([
      for e in kubernetes_deployment_v1.backend.spec[0].template[0].spec[0].container[0].env : e.name
      if try(e.value_from[0].config_map_key_ref[0].name == "chbrx-smtp-hollybike" && e.value_from[0].config_map_key_ref[0].optional && e.value_from[0].config_map_key_ref[0].key == e.name, false)
    ]) == toset(["SMTP_CA_PEM", "SMTP_URL", "SMTP_PORT", "SMTP_SENDER", "SMTP_STARTTLS"])
    error_message = "Expected only public, optional SMTP settings for the hollybike server."
  }
  assert {
    condition     = one([for e in kubernetes_deployment_v1.backend.spec[0].template[0].spec[0].container[0].env : e.value if e.name == "PUBLIC_WEB_ORIGIN"]) == "https://hollybike.chbrx.com"
    error_message = "Password reset links must point at the web client."
  }
}
