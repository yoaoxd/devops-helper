terraform {
  required_version = ">= 1.7"
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 2.37" }
  }
}

variable "name" { type = string }

variable "pod_limit" {
  type    = number
  default = 20
  validation {
    condition     = var.pod_limit >= 1 && var.pod_limit == floor(var.pod_limit)
    error_message = "Use a positive whole number of pods."
  }
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name   = var.name
    labels = { "pod-security.kubernetes.io/enforce" = "restricted" }
  }
}

resource "kubernetes_resource_quota_v1" "this" {
  metadata {
    name      = "pod-quota"
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }
  spec {
    hard = { pods = tostring(var.pod_limit) }
  }
}

resource "kubernetes_network_policy_v1" "deny" {
  metadata {
    name      = "default-deny"
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }
  spec {
    pod_selector {}
    policy_types = ["Ingress", "Egress"]
  }
}
output "namespace" { value = kubernetes_namespace_v1.this.metadata[0].name }
