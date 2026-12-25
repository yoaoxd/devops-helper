terraform {
  required_version = ">= 1.7"
  required_providers {
    google = { source = "hashicorp/google", version = "~> 7.0" }
  }
}

variable "name" { type = string }

variable "project" { type = string }
variable "location" { type = string }

resource "google_storage_bucket" "this" {
  project                     = var.project
  name                        = var.name
  location                    = var.location
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  versioning { enabled = true }
}

output "id" { value = google_storage_bucket.this.id }
output "url" { value = google_storage_bucket.this.url }
