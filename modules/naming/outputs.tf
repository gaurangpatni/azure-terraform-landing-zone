output "names" {
  description = "Map of resource type to name."
  value       = local.names
}

output "region_code" {
  description = "Short region code used in names, for example eus2."
  value       = local.region
}
