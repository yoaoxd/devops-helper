mock_provider "aws" {}
mock_provider "azurerm" {}
mock_provider "google" {}
mock_provider "kubernetes" {}

run "network_layout" {
  command = plan
  assert {
    condition     = module.aws_network.ranges["us-east-1b"] == "10.10.16.0/20" && module.azure_network.ranges["endpoints"] == "10.20.16.0/20"
    error_message = "Subnet indexes must remain stable."
  }
  assert {
    condition     = module.gcp_network.ranges.pods == "10.30.128.0/17" && module.gcp_network.ranges.services == "10.30.16.0/20" && module.gcp_network.ranges.nodes == "10.30.0.0/20"
    error_message = "GKE IP ranges changed."
  }
  assert {
    condition     = module.tenant.namespace == "predict"
    error_message = "Unexpected namespace."
  }
}

run "reject_duplicate_indexes" {
  command = plan
  module { source = "../../modules/aws-vpc" }
  variables {
    name  = "invalid"
    cidr  = "10.10.0.0/16"
    zones = { "us-east-1a" = 1, "us-east-1b" = 1 }
  }
  expect_failures = [var.zones]
}

run "private_bucket" {
  command = plan
  module { source = "../../modules/gcp-bucket" }
  variables {
    name     = "lab-bucket"
    project  = "example-project-id"
    location = "US"
  }
  assert {
    condition     = google_storage_bucket.this.public_access_prevention == "enforced" && google_storage_bucket.this.uniform_bucket_level_access && google_storage_bucket.this.versioning[0].enabled
    error_message = "Storage safeguards changed."
  }
}
