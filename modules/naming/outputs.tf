output "names" {
  description = "Map of resource names that follow the landing zone convention."
  value       = local.names
}

output "tags" {
  description = "Mandatory tags merged with any extra tags. Apply to every resource."
  value       = local.tags
}

output "region_code" {
  description = "Short region code used in names, for example `eus2`."
  value       = local.region_code
}

output "mandatory_tag_keys" {
  description = "The four business tag keys that Azure Policy requires on every resource group."
  value       = sort(keys(local.mandatory_tags))
}
