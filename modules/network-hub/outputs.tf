output "virtual_network_id" {
  description = "Hub VNet resource ID. Spokes use it for peering."
  value       = azurerm_virtual_network.hub.id
}

output "virtual_network_name" {
  description = "Hub VNet name."
  value       = azurerm_virtual_network.hub.name
}

output "shared_services_subnet_id" {
  description = "Subnet ID for shared private endpoints."
  value       = azurerm_subnet.shared.id
}

output "private_dns_zone_ids" {
  description = "Map of private DNS zone name to resource ID."
  value       = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}

output "firewall_private_ip" {
  description = "Private IP of Azure Firewall, or null when the firewall is disabled. Spokes route 0.0.0.0/0 here."
  value       = var.enable_firewall ? azurerm_firewall.this[0].ip_configuration[0].private_ip_address : null
}
