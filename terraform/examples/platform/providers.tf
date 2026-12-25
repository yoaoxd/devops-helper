terraform {
  required_version = ">= 1.7, < 2.0"
  required_providers {
    aws        = { source = "hashicorp/aws", version = "~> 6.0" }
    azurerm    = { source = "hashicorp/azurerm", version = "~> 4.0" }
    google     = { source = "hashicorp/google", version = "~> 7.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 2.37" }
  }
}

provider "azurerm" {
  features {}
  storage_use_azuread = true
}
