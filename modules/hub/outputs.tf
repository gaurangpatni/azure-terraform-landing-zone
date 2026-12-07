output "virtual_network_id" {
  description = "Hub VNet ID; every spoke peers with it."
  value       = module.vnet.resource_id
}

output "virtual_network_name" {
  description = "Hub VNet name."
  value       = module.vnet.name
}

output "firewall_private_ip" {
  description = "Next hop for spoke routes. Null on the trial profile."
  value       = var.firewall_enabled ? azurerm_firewall.this[0].ip_configuration[0].private_ip_address : null
}

output "private_dns_zone_ids" {
  description = "Key => private DNS zone ID."
  value       = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}
