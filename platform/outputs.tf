output "hub_virtual_network_id" {
  description = "Hub VNet ID."
  value       = module.hub.virtual_network_id
}

output "firewall_private_ip" {
  description = "Hub firewall IP (null on the trial profile)."
  value       = module.hub.firewall_private_ip
}

output "log_analytics_workspace_id" {
  description = "Central Log Analytics workspace ID."
  value       = azurerm_log_analytics_workspace.this.id
}

output "policy_keys" {
  description = "Guardrails assigned."
  value       = module.governance.policy_keys
}

output "hub_services" {
  description = "Which per-hour hub services this profile deploys."
  value = {
    firewall = local.production
    bastion  = local.production
  }
}
