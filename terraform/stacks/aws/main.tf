terraform {
  required_version = ">= 1.10, < 2.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "= 6.75.0" }
  }
}
variable "name" { type = string }
variable "region" { type = string }
variable "zones" { type = map(number) }
variable "kubernetes_version" { type = string }
variable "management_cidr" { type = string }
variable "bootstrap_role_arn" { type = string }
variable "account_id" { type = string }
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]
}
module "cluster" {
  source             = "../../modules/eks"
  name               = var.name
  zones              = var.zones
  kubernetes_version = var.kubernetes_version
  management_cidr    = var.management_cidr
  bootstrap_role_arn = var.bootstrap_role_arn
}
output "cluster_name" { value = module.cluster.name }
output "network_id" { value = module.cluster.network_id }
output "private_routes" { value = module.cluster.private_routes }
output "private_subnets" { value = module.cluster.private_subnets }
