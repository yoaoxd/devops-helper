terraform {
  required_version = ">= 1.10, < 2.0"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "= 4.81.0" }
  }
}
variable "name" { type = string }
variable "tenant_id" { type = string }
variable "region" { type = string }
variable "kubernetes_version" { type = string }
variable "bootstrap_object_id" { type = string }
provider "azurerm" {
  features {}
  resource_provider_registrations = "none"
}
module "cluster" {
  tenant_id           = var.tenant_id
  source              = "../../modules/aks"
  name                = var.name
  region              = var.region
  kubernetes_version  = var.kubernetes_version
  bootstrap_object_id = var.bootstrap_object_id
}
output "cluster_name" { value = module.cluster.name }
output "network_id" { value = module.cluster.network_id }
output "resource_group" { value = module.cluster.resource_group }
output "private_fqdn" { value = module.cluster.private_fqdn }
