locals {
  legacy_chart_version = "0.14.2"
  chart_version        = coalesce(var.chart_version, var.controller == null ? local.legacy_chart_version : "0.15.1")
  runner_namespace     = data.kubernetes_namespace_v1.actions_runner.metadata[0].name

  # Bind the chart to the verified controller instead of Helm's cluster-wide lookup.
  controller_values = var.controller == null ? {} : {
    controllerServiceAccount = {
      namespace = var.controller.namespace
      name      = data.kubernetes_resource.controller[0].object.spec.template.spec.serviceAccountName
    }
  }
}

data "kubernetes_resource" "controller" {
  count       = var.controller == null ? 0 : 1
  api_version = "apps/v1"
  kind        = "Deployment"

  metadata {
    namespace = var.controller.namespace
    name      = var.controller.name
  }

  lifecycle {
    postcondition {
      condition = try(
        self.object.metadata.labels["app.kubernetes.io/part-of"] == "gha-rs-controller" &&
        self.object.metadata.labels["app.kubernetes.io/version"] == local.chart_version &&
        endswith(split("@", one([for c in self.object.spec.template.spec.containers : c.image if c.name == "manager"]))[0], ":${local.chart_version}"),
        false
      )
      error_message = "The external ARC controller and its manager image must match chart ${local.chart_version}."
    }
    postcondition {
      condition = try(
        length(self.object.spec.template.spec.serviceAccountName) > 0 &&
        lookup(self.object.metadata.labels, "actions.github.com/controller-watch-single-namespace", local.runner_namespace) == local.runner_namespace &&
        self.object.status.observedGeneration == self.object.metadata.generation &&
        self.object.spec.replicas > 0 &&
        self.object.status.replicas == self.object.spec.replicas &&
        self.object.status.updatedReplicas == self.object.spec.replicas &&
        self.object.status.availableReplicas == self.object.spec.replicas,
        false
      )
      error_message = "Wait for a complete ARC rollout with a service account watching the runner namespace."
    }
  }
}
