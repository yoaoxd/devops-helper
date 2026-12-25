terraform {
  required_version = ">= 1.7"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" }
  }
}

variable "name" { type = string }

variable "location" { type = string }
variable "resource_group" { type = string }
variable "cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.cidr)) && can(cidrsubnet(var.cidr, 4, 15)) && try(tonumber(split("/", var.cidr)[1]) <= 24, false)
    error_message = "Use an IPv4 network large enough for sixteen /28 or larger subnets."
  }
}
variable "subnets" {
  type = map(number)
  validation {
    condition     = length(var.subnets) > 0 && length(distinct(values(var.subnets))) == length(var.subnets) && alltrue([for i in values(var.subnets) : i == floor(i) && i >= 0 && i <= 15])
    error_message = "Provide distinct subnet indexes in 0–15."
  }
}

resource "azurerm_virtual_network" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group
  address_space       = [var.cidr]
}

resource "azurerm_subnet" "this" {
  for_each                        = var.subnets
  name                            = each.key
  resource_group_name             = var.resource_group
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [cidrsubnet(var.cidr, 4, each.value)]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "this" {
  name                = "${var.name}-internal"
  location            = var.location
  resource_group_name = var.resource_group
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each                  = azurerm_subnet.this
  subnet_id                 = each.value.id
  network_security_group_id = azurerm_network_security_group.this.id
}

output "id" { value = azurerm_virtual_network.this.id }
output "subnets" { value = { for k, s in azurerm_subnet.this : k => s.id } }
output "ranges" { value = { for k, s in azurerm_subnet.this : k => s.address_prefixes[0] } }
