terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.66, < 5.0" }
  }
}
variable "name" { type = string }
variable "tenant_id" { type = string }
variable "region" { type = string }
variable "kubernetes_version" { type = string }
variable "bootstrap_object_id" {
  description = "Entra service principal object ID, distinct from the application/client ID."
  type        = string
  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.bootstrap_object_id))
    error_message = "Supply an Entra service principal object ID."
  }
}
variable "zones" {
  type    = list(string)
  default = ["1", "2", "3"]
  validation {
    condition     = length(distinct(var.zones)) >= 2 && length(distinct(var.zones)) == length(var.zones) && alltrue([for z in var.zones : contains(["1", "2", "3"], z)])
    error_message = "Supply two or three distinct supported availability zones."
  }
}

resource "azurerm_resource_group" "this" {
  name     = "${var.name}-rg"
  location = var.region
}
module "network" {
  source         = "../azure-vnet"
  name           = "${var.name}-vnet"
  resource_group = azurerm_resource_group.this.name
  location       = var.region
  cidr           = "10.20.0.0/16"
  subnets        = { nodes = 0, endpoints = 2 }
}
resource "azurerm_public_ip" "nat" {
  name                = "${var.name}-outbound"
  location            = var.region
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "Standard"
  allocation_method   = "Static"
}
resource "azurerm_nat_gateway" "this" {
  name                = "${var.name}-nat"
  location            = var.region
  resource_group_name = azurerm_resource_group.this.name
  sku_name            = "Standard"
}
resource "azurerm_nat_gateway_public_ip_association" "nat" {
  nat_gateway_id       = azurerm_nat_gateway.this.id
  public_ip_address_id = azurerm_public_ip.nat.id
}
resource "azurerm_subnet_nat_gateway_association" "nodes" {
  subnet_id      = module.network.subnets["nodes"]
  nat_gateway_id = azurerm_nat_gateway.this.id
}
resource "azurerm_user_assigned_identity" "control" {
  name                = "${var.name}-control"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.region
}
resource "azurerm_role_assignment" "network" {
  scope                            = module.network.id
  role_definition_name             = "Network Contributor"
  principal_id                     = azurerm_user_assigned_identity.control.principal_id
  skip_service_principal_aad_check = true
}
resource "azurerm_kubernetes_cluster" "this" {
  name                                = var.name
  location                            = var.region
  resource_group_name                 = azurerm_resource_group.this.name
  dns_prefix                          = var.name
  kubernetes_version                  = var.kubernetes_version
  sku_tier                            = "Standard"
  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = false
  private_dns_zone_id                 = "System"
  run_command_enabled                 = false
  role_based_access_control_enabled   = true
  local_account_disabled              = true
  oidc_issuer_enabled                 = true
  workload_identity_enabled           = true
  azure_active_directory_role_based_access_control {
    azure_rbac_enabled = true
    tenant_id          = var.tenant_id
  }
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.control.id]
  }
  default_node_pool {
    name                        = "system"
    vm_size                     = "Standard_D4s_v5"
    vnet_subnet_id              = module.network.subnets["nodes"]
    node_public_ip_enabled      = false
    zones                       = var.zones
    auto_scaling_enabled        = true
    min_count                   = 3
    max_count                   = 9
    temporary_name_for_rotation = "sysrotate"
  }
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    load_balancer_sku   = "standard"
    outbound_type       = "userAssignedNATGateway"
    pod_cidr            = "10.21.0.0/16"
    service_cidr        = "172.21.0.0/20"
    dns_service_ip      = "172.21.0.10"
  }
  depends_on = [module.network, azurerm_nat_gateway_public_ip_association.nat, azurerm_subnet_nat_gateway_association.nodes, azurerm_role_assignment.network]
}
resource "azurerm_role_assignment" "bootstrap" {
  for_each             = toset(["Azure Kubernetes Service Cluster User Role", "Azure Kubernetes Service RBAC Cluster Admin"])
  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = each.key
  principal_id         = var.bootstrap_object_id
}
output "name" { value = azurerm_kubernetes_cluster.this.name }
output "network_id" { value = module.network.id }
output "resource_group" { value = azurerm_resource_group.this.name }
output "private_fqdn" { value = azurerm_kubernetes_cluster.this.private_fqdn }
