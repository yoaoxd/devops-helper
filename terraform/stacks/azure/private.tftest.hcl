mock_provider "azurerm" {}
variables {
  name                = "test-aks"
  region              = "eastus"
  kubernetes_version  = "1.35"
  bootstrap_object_id = "00000000-0000-4000-8000-000000000001"
  tenant_id           = "00000000-0000-4000-8000-000000000002"
}
run "root" {
  command = plan
  assert {
    condition     = output.resource_group == "test-aks-rg"
    error_message = "Unexpected resource group."
  }
}
run "private_overlay" {
  command = plan
  module { source = "../../modules/aks" }
  assert {
    condition     = azurerm_kubernetes_cluster.this.private_cluster_enabled && !azurerm_kubernetes_cluster.this.private_cluster_public_fqdn_enabled && azurerm_kubernetes_cluster.this.local_account_disabled && !azurerm_kubernetes_cluster.this.default_node_pool[0].node_public_ip_enabled
    error_message = "AKS must use a private endpoint and Entra ID."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.network_profile[0].network_policy == "cilium" && azurerm_kubernetes_cluster.this.network_profile[0].outbound_type == "userAssignedNATGateway" && module.network.ranges["nodes"] == "10.20.0.0/20"
    error_message = "AKS network contract changed."
  }
}
run "reject_single_zone" {
  command = plan
  module { source = "../../modules/aks" }
  variables { zones = ["1"] }
  expect_failures = [var.zones]
}
