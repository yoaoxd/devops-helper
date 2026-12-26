terraform {
  required_version = ">= 1.10"
  required_providers {
    helm = { source = "hashicorp/helm", version = "~> 3.0" }
  }
}
variable "cloud" {
  type = string
  validation {
    condition     = contains(["aws", "azure", "gcp"], var.cloud)
    error_message = "Use aws, azure or gcp."
  }
}
variable "client_cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.client_cidr)) && can(regex("^(10[.]|172[.](1[6-9]|2[0-9]|3[01])[.]|192[.]168[.]).*/(1[6-9]|2[0-9]|3[0-2])$", var.client_cidr))
    error_message = "Specify an RFC 1918 client CIDR of /16 or smaller."
  }
}

resource "helm_release" "kong" {
  name             = "kong"
  namespace        = "kong"
  create_namespace = true
  repository       = "https://charts.konghq.com"
  chart            = "ingress"
  version          = "0.25.0"
  atomic           = true
  wait             = true
  cleanup_on_fail  = true
  timeout          = 1200
  max_history      = 5
  values = [
    file("${path.module}/values.yaml"),
    file("${path.module}/${var.cloud}.yaml"),
    yamlencode({ gateway = { proxy = { loadBalancerSourceRanges = [var.client_cidr] } } })
  ]
}
output "service" { value = "${helm_release.kong.name}-gateway-proxy" }
