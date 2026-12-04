output "spoke_virtual_network_id" {
  description = "Spoke VNet ID."
  value       = module.spoke.virtual_network_id
}

output "subnet_ids" {
  description = "Map of subnet key to subnet ID, for workload deployments."
  value       = module.spoke.subnet_ids
}

output "key_vault_uri" {
  description = "URI of this environment's Key Vault (private endpoint only)."
  value       = module.key_vault.vault_uri
}

output "resource_group_names" {
  description = "Resource groups created by this root."
  value = {
    network  = azurerm_resource_group.network.name
    security = azurerm_resource_group.security.name
  }
}
