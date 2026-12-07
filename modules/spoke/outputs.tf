output "virtual_network_id" {
  description = "Spoke VNet ID."
  value       = module.vnet.resource_id
}

output "subnet_ids" {
  description = "Subnet role => subnet ID."
  value       = { for k, s in module.vnet.subnets : k => s.resource_id }
}

output "nsg_rule_keys" {
  description = "'<subnet>/<rule>' keys of every security rule, for review and tests."
  value       = sort(keys(local.nsg_rules))
}
