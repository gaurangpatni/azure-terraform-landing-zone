output "principal_id" {
  description = "Managed identity the VMs use to reach the database and Key Vault."
  value       = azurerm_user_assigned_identity.this.principal_id
}

output "internal_endpoints" {
  description = "Tier => private IP of its internal load balancer."
  value       = { for k, lb in azurerm_lb.this : k => lb.frontend_ip_configuration[0].private_ip_address }
}
