mock_provider "kubernetes" {}
mock_provider "helm" {}

run "preserve_frontend_paths" {
  command = plan
  module { source = "./frontend" }
  variables {
    namespace = "hollybike"
    image     = "test.invalid/frontend"
    domain    = "club.example.invalid"
  }
  assert {
    condition = alltrue([
      for ingress in [kubernetes_ingress_v1.hollybike_frontend_spa, kubernetes_ingress_v1.hollybike_frontend_assets] :
      !contains(keys(ingress.metadata[0].annotations), "nginx.ingress.kubernetes.io/rewrite-target")
    ])
    error_message = "The frontend must receive the original tool, font, script and App Links paths."
  }
  assert {
    condition = alltrue([
      for path in kubernetes_ingress_v1.hollybike_frontend_spa.spec[0].rule[0].http[0].path :
      path.path == "/" && path.path_type == "Prefix"
    ])
    error_message = "The frontend must handle both static resources and client-side routes."
  }
}
