data "kubernetes_namespace_v1" "actions_runner" {
  metadata {
    name = "actions-runner"
  }
}
