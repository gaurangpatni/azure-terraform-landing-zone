output "assignment_ids" {
  description = "Policy assignment IDs, keyed by '<subscription>/<policy>' or by policy at management group scope."
  value = merge(
    { for k, v in azurerm_management_group_policy_assignment.this : k => v.id },
    { for k, v in azurerm_subscription_policy_assignment.this : k => v.id },
  )
}

output "policy_keys" {
  description = "Short keys of every policy assigned."
  value       = sort(keys(local.policies))
}
