resource "helm_release" "runner_scale_set" {
  name      = "hollybike-runner"
  namespace = local.runner_namespace

  repository = "oci://ghcr.io/actions/actions-runner-controller-charts"
  chart      = "gha-runner-scale-set"
  version    = local.chart_version

  lifecycle {
    precondition {
      condition     = var.controller != null || local.chart_version == local.legacy_chart_version
      error_message = "Set action_runner_controller to the upgraded external ARC Deployment before changing the scale-set chart."
    }
  }

  values = [
    yamlencode(merge({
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
    }, local.controller_values))
  ]
}
