output "virtual_network_id" {
  description = "Spoke VNet resource ID."
  value       = azurerm_virtual_network.spoke.id
}

output "virtual_network_name" {
  description = "Spoke VNet name."
  value       = azurerm_virtual_network.spoke.name
}

output "subnet_ids" {
  description = "Map of subnet key to subnet resource ID."
  value       = { for k, s in azurerm_subnet.this : k => s.id }
}

output "private_endpoint_subnet_id" {
  description = "ID of the first subnet marked private_endpoints = true, or null if none."
  value       = try([for k, s in var.subnets : azurerm_subnet.this[k].id if s.private_endpoints][0], null)
}
