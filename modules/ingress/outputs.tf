output "backend_pool_id" {
  description = "Backend pool ID. VM scale sets join it with application_gateway_backend_address_pool_ids."
  value       = one([for p in azurerm_application_gateway.this.backend_address_pool : p.id if p.name == local.pool])
}

output "public_ip_address" {
  description = "Public IP users connect to."
  value       = azurerm_public_ip.this.ip_address
}
