output "assignment_ids" {
  description = "Map of assignment name to assignment resource ID."
  value = merge(
    {
      (azurerm_subscription_policy_assignment.allowed_locations.name)             = azurerm_subscription_policy_assignment.allowed_locations.id
      (azurerm_subscription_policy_assignment.allowed_locations_rg.name)          = azurerm_subscription_policy_assignment.allowed_locations_rg.id
      (azurerm_subscription_policy_assignment.key_vault_deletion_protection.name) = azurerm_subscription_policy_assignment.key_vault_deletion_protection.id
    },
    { for a in azurerm_subscription_policy_assignment.require_tag_on_rg : a.name => a.id },
    { for a in azurerm_subscription_policy_assignment.deny_public_ip_on_nic : a.name => a.id },
  )
}
