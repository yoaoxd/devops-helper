terraform {
  required_version = ">= 1.10"
  required_providers {
    google = { source = "hashicorp/google", version = ">= 7.20, < 8.0" }
  }
}
variable "project" { type = string }
variable "region" { type = string }
variable "name" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{3,20}[a-z0-9]$", var.name))
    error_message = "Choose a lowercase 5–22 character cluster name."
  }
}
variable "management_cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.management_cidr)) && can(regex("^(10[.]|172[.](1[6-9]|2[0-9]|3[01])[.]|192[.]168[.]).*/(2[0-9]|3[0-2])$", var.management_cidr))
    error_message = "Use a private runner CIDR of /20 or smaller."
  }
}

module "network" {
  source  = "../gcp-vpc"
  project = var.project
  name    = "${var.name}-vpc"
  region  = var.region
  cidr    = "10.30.0.0/16"
}
resource "google_compute_router" "this" {
  project = var.project
  name    = "${var.name}-router"
  region  = var.region
  network = module.network.id
}
resource "google_compute_router_nat" "this" {
  project                            = var.project
  name                               = "${var.name}-nat"
  region                             = var.region
  router                             = google_compute_router.this.name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"
  subnetwork {
    name                    = module.network.subnet
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}
resource "google_service_account" "nodes" {
  project    = var.project
  account_id = "${var.name}-nodes"
}
resource "google_project_iam_member" "nodes" {
  for_each = toset(["roles/container.defaultNodeServiceAccount", "roles/artifactregistry.reader"])
  project  = var.project
  role     = each.key
  member   = "serviceAccount:${google_service_account.nodes.email}"
}
# KIC's validating webhook listens on TCP 8080, outside GKE's usual
# control-plane firewall ports. Scope it to the control plane and node identity.
resource "google_compute_firewall" "admission" {
  project                 = var.project
  name                    = "${var.name}-admission"
  network                 = module.network.id
  source_ranges           = ["172.22.0.0/28"]
  target_service_accounts = [google_service_account.nodes.email]
  allow {
    protocol = "tcp"
    ports    = ["8080"]
  }
}

resource "google_container_cluster" "this" {
  name                     = var.name
  project                  = var.project
  location                 = var.region
  network                  = module.network.id
  subnetwork               = module.network.subnet
  networking_mode          = "VPC_NATIVE"
  deletion_protection      = true
  remove_default_node_pool = true
  initial_node_count       = 1
  enable_l4_ilb_subsetting = true
  datapath_provider        = "ADVANCED_DATAPATH"
  release_channel { channel = "REGULAR" }
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = true
    master_ipv4_cidr_block  = "172.22.0.0/28"
    master_global_access_config { enabled = false }
  }
  control_plane_endpoints_config {
    dns_endpoint_config { allow_external_traffic = false }
    ip_endpoints_config { enabled = true }
  }
  master_authorized_networks_config {
    private_endpoint_enforcement_enabled = true
    gcp_public_cidrs_access_enabled      = false
    cidr_blocks {
      display_name = "management"
      cidr_block   = var.management_cidr
    }
    cidr_blocks {
      display_name = "nodes"
      cidr_block   = module.network.ranges.nodes
    }
  }
  workload_identity_config { workload_pool = "${var.project}.svc.id.goog" }
  node_config {
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
  }
  lifecycle {
    # The temporary default pool is removed after creation.
    ignore_changes = [node_config]
  }
  depends_on = [google_project_iam_member.nodes, google_compute_router_nat.this]
}
resource "google_container_node_pool" "system" {
  name               = "system"
  project            = var.project
  cluster            = google_container_cluster.this.name
  location           = var.region
  initial_node_count = 1
  autoscaling {
    min_node_count = 1
    max_node_count = 3
  }
  management {
    auto_upgrade = true
    auto_repair  = true
  }
  node_config {
    machine_type    = "e2-standard-4"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    metadata        = { disable-legacy-endpoints = "true" }
    workload_metadata_config { mode = "GKE_METADATA" }
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }
}
output "name" { value = google_container_cluster.this.name }
output "network_id" { value = module.network.id }
output "ranges" { value = module.network.ranges }
output "private_endpoint" { value = google_container_cluster.this.private_cluster_config[0].private_endpoint }
