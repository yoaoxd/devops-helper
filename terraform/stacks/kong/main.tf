terraform {
  required_version = ">= 1.10, < 2.0"
  required_providers {
    helm = { source = "hashicorp/helm", version = "~> 3.0" }
  }
}
variable "cloud" { type = string }
variable "client_cidr" { type = string }
# KUBE_CONFIG_PATH points at a one-job, single-context kubeconfig.
provider "helm" {}
module "edge" {
  source      = "../../modules/kong"
  cloud       = var.cloud
  client_cidr = var.client_cidr
}
output "service" { value = module.edge.service }
