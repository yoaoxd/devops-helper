terraform {
  required_version = ">= 1.10, < 2.0"
  required_providers {
    google = { source = "hashicorp/google", version = "= 7.46.2" }
  }
}
variable "project" { type = string }
variable "region" { type = string }
variable "name" { type = string }
variable "management_cidr" { type = string }
provider "google" {
  project = var.project
  region  = var.region
}
module "cluster" {
  source          = "../../modules/gke"
  project         = var.project
  region          = var.region
  name            = var.name
  management_cidr = var.management_cidr
}
output "cluster_name" { value = module.cluster.name }
output "network_id" { value = module.cluster.network_id }
output "ranges" { value = module.cluster.ranges }
output "private_endpoint" { value = module.cluster.private_endpoint }
