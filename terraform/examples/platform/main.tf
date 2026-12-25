# Test composition only. Select the modules for one environment in your root.
module "aws_network" {
  source = "../../modules/aws-vpc"
  name   = "lab"
  zones  = { "us-east-1a" = 0, "us-east-1b" = 1 }
  cidr   = "10.10.0.0/16"
}

module "aws_artifacts" {
  source = "../../modules/aws-bucket"
  name   = "example-replace-aws-artifacts"
}

module "azure_network" {
  source         = "../../modules/azure-vnet"
  name           = "lab"
  resource_group = "example-rg"
  location       = "eastus"
  cidr           = "10.20.0.0/16"
  subnets        = { nodes = 0, endpoints = 1 }
}

module "azure_artifacts" {
  source         = "../../modules/azure-storage"
  name           = "examplereplacelabstore"
  resource_group = "example-rg"
  location       = "eastus"
}

module "gcp_network" {
  source  = "../../modules/gcp-vpc"
  name    = "lab"
  project = "example-project-id"
  region  = "us-central1"
  cidr    = "10.30.0.0/16"
}

module "gcp_artifacts" {
  source   = "../../modules/gcp-bucket"
  name     = "example-replace-gcp-artifacts"
  project  = "example-project-id"
  location = "US-CENTRAL1"
}

module "tenant" {
  source = "../../modules/kubernetes-namespace"
  name   = "predict"
}
