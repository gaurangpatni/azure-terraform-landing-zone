output "hub_virtual_network_id" {
  description = "Hub VNet ID."
  value       = module.hub.virtual_network_id
}

output "log_analytics_workspace_id" {
  description = "Central Log Analytics workspace ID."
  value       = module.log_analytics.id
}

output "platform_key_vault_uri" {
  description = "URI of the platform Key Vault (reachable only through the private endpoint)."
  value       = module.key_vault.vault_uri
}

output "firewall_private_ip" {
  description = "Set hub_firewall_private_ip in dev and prod to this value when the firewall is enabled."
  value       = module.hub.firewall_private_ip
}

output "policy_assignment_ids" {
  description = "Azure Policy assignments created at subscription scope."
  value       = module.policy.assignment_ids
}
