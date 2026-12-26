mock_provider "google" {}
variables {
  project         = "example-lab-project"
  name            = "test-gke"
  region          = "us-central1"
  management_cidr = "10.80.0.0/24"
}
run "root" {
  command = plan
  assert {
    condition     = output.ranges.pods == "10.30.128.0/17" && output.ranges.services == "10.30.16.0/20"
    error_message = "GKE secondary ranges changed."
  }
}
run "private_regional" {
  command = plan
  module { source = "../../modules/gke" }
  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_endpoint && google_container_cluster.this.private_cluster_config[0].enable_private_nodes && google_container_cluster.this.master_authorized_networks_config[0].private_endpoint_enforcement_enabled && !google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].allow_external_traffic
    error_message = "Private API or management allowlist disabled."
  }
  assert {
    condition     = google_container_cluster.this.datapath_provider == "ADVANCED_DATAPATH" && google_container_node_pool.system.node_config[0].workload_metadata_config[0].mode == "GKE_METADATA"
    error_message = "Check Dataplane V2 and Workload Identity."
  }
}
run "reject_world" {
  command = plan
  module { source = "../../modules/gke" }
  variables { management_cidr = "0.0.0.0/0" }
  expect_failures = [var.management_cidr]
}
