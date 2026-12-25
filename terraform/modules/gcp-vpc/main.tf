terraform {
  required_version = ">= 1.7"
  required_providers {
    google = { source = "hashicorp/google", version = "~> 7.0" }
  }
}

variable "name" { type = string }

variable "project" { type = string }
variable "region" { type = string }
variable "cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.cidr)) && try(tonumber(split("/", var.cidr)[1]) <= 24, false)
    error_message = "Provide an IPv4 network of /24 or larger."
  }
}

resource "google_compute_network" "this" {
  project                 = var.project
  name                    = var.name
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "this" {
  project                  = var.project
  name                     = "${var.name}-nodes"
  region                   = var.region
  network                  = google_compute_network.this.id
  private_ip_google_access = true
  ip_cidr_range            = cidrsubnet(var.cidr, 4, 0)
  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = cidrsubnet(var.cidr, 1, 1)
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = cidrsubnet(var.cidr, 4, 1)
  }
}

output "id" { value = google_compute_network.this.id }
output "subnet" { value = google_compute_subnetwork.this.id }
output "ranges" { value = merge({ nodes = google_compute_subnetwork.this.ip_cidr_range }, { for r in google_compute_subnetwork.this.secondary_ip_range : r.range_name => r.ip_cidr_range }) }
