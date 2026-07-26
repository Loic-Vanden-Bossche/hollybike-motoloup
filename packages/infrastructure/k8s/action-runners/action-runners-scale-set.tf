resource "helm_release" "runner_scale_set" {
  name      = "hollybike-runner"
  namespace = data.kubernetes_namespace_v1.actions_runner.metadata[0].name

  repository = "oci://ghcr.io/actions/actions-runner-controller-charts"
  chart      = "gha-runner-scale-set"
  version    = var.chart_version

  values = [
    yamlencode({
      githubConfigUrl    = "https://github.com/${var.repository_name}"
      githubConfigSecret = var.github_config_secret
      runnerScaleSetName = "hollybike-runner"
      minRunners         = 1
      maxRunners         = 5
      containerMode = {
        type = "dind"
      }
      template = {
        spec = {
          imagePullSecrets = [
            {
              name = var.docker_secret_name
            }
          ]
          containers = [
            {
              name    = "runner"
              image   = lower(var.image)
              command = ["/home/runner/run.sh"]
            }
          ]
        }
      }
    })
  ]
}
