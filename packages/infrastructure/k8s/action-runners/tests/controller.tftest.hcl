mock_provider "kubernetes" {}
mock_provider "helm" {}

variables {
  repository_name      = "test/hollybike"
  image                = "ghcr.io/actions/actions-runner:2.339.1"
  github_config_secret = "test-github"
  docker_secret_name   = "test-registry"
}

override_data {
  target = data.kubernetes_resource.controller
  values = {
    object = {
      metadata = {
        generation = 3
        labels = {
          "app.kubernetes.io/part-of"                            = "gha-rs-controller"
          "app.kubernetes.io/version"                            = "0.15.1"
          "actions.github.com/controller-watch-single-namespace" = "actions-runner"
        }
      }
      spec = {
        replicas = 1
        template = {
          spec = {
            serviceAccountName = "arc-sa"
            containers         = [{ name = "manager", image = "ghcr.io/actions/gha-runner-scale-set-controller:0.15.1" }]
          }
        }
      }
      status = { observedGeneration = 3, replicas = 1, updatedReplicas = 1, availableReplicas = 1 }
    }
  }
}

run "legacy_scale_set_needs_no_controller_access" {
  command = plan

  assert {
    condition = (
      length(data.kubernetes_resource.controller) == 0 &&
      helm_release.runner_scale_set.version == "0.14.2" &&
      !can(yamldecode(helm_release.runner_scale_set.values[0]).controllerServiceAccount)
    )
    error_message = "The existing scale set must keep its chart and Helm controller discovery."
  }
}

run "block_unverified_chart_upgrade" {
  command = plan

  variables {
    chart_version = "0.15.1"
  }

  expect_failures = [helm_release.runner_scale_set]
}

run "verified_controller_enables_matching_chart" {
  command = plan

  variables {
    controller = { name = "arc", namespace = "arc-system" }
  }

  assert {
    condition = (
      helm_release.runner_scale_set.version == "0.15.1" &&
      yamldecode(helm_release.runner_scale_set.values[0]).controllerServiceAccount == { name = "arc-sa", namespace = "arc-system" }
    )
    error_message = "The new chart must use the verified controller's service account."
  }
}

run "reject_unknown_controller" {
  command = plan

  variables {
    controller = { name = "other", namespace = "arc-system" }
  }

  override_data {
    target = data.kubernetes_resource.controller
    values = { object = { metadata = { labels = {} } } }
  }

  expect_failures = [data.kubernetes_resource.controller]
}

run "reject_chart_controller_mismatch" {
  command = plan

  variables {
    controller    = { name = "arc", namespace = "arc-system" }
    chart_version = "0.14.2"
  }

  expect_failures = [data.kubernetes_resource.controller]
}
