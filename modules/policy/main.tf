# Azure Policy assignments at subscription scope.
# Only built-in definitions are used, referenced by their fixed definition ID,
# so there is no custom policy JSON to maintain.

locals {
  builtin = {
    # "Allowed locations": denies resources outside the approved regions.
    allowed_locations = "/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c"

    # "Allowed locations for resource groups": same rule for resource groups.
    allowed_locations_rg = "/providers/Microsoft.Authorization/policyDefinitions/e765b5de-1225-4ba3-bd56-1ac6695af988"

    # "Require a tag on resource groups": denies a resource group without the tag.
    require_tag_on_rg = "/providers/Microsoft.Authorization/policyDefinitions/96670d01-0a4d-4649-9c89-2d3abc0a5025"

    # "Network interfaces should not have public IPs": denies NICs with a public IP.
    deny_public_ip_on_nic = "/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114"

    # "Key vaults should have deletion protection enabled": purge protection required.
    key_vault_deletion_protection = "/providers/Microsoft.Authorization/policyDefinitions/0b60c0b2-2dc2-4e1c-b5c9-abbed971de53"
  }
}

resource "azurerm_subscription_policy_assignment" "allowed_locations" {
  name                 = "${var.name_prefix}-allowed-locations"
  display_name         = "Allowed locations"
  subscription_id      = var.subscription_id
  policy_definition_id = local.builtin.allowed_locations
  enforce              = var.enforce

  parameters = jsonencode({
    listOfAllowedLocations = { value = var.allowed_locations }
  })

  non_compliance_message {
    content = "Resources must be created in: ${join(", ", var.allowed_locations)}."
  }
}

resource "azurerm_subscription_policy_assignment" "allowed_locations_rg" {
  name                 = "${var.name_prefix}-allowed-locations-rg"
  display_name         = "Allowed locations for resource groups"
  subscription_id      = var.subscription_id
  policy_definition_id = local.builtin.allowed_locations_rg
  enforce              = var.enforce

  parameters = jsonencode({
    listOfAllowedLocations = { value = var.allowed_locations }
  })

  non_compliance_message {
    content = "Resource groups must be created in: ${join(", ", var.allowed_locations)}."
  }
}

resource "azurerm_subscription_policy_assignment" "require_tag_on_rg" {
  for_each = var.required_tags

  name                 = "${var.name_prefix}-require-tag-${each.value}"
  display_name         = "Require tag '${each.value}' on resource groups"
  subscription_id      = var.subscription_id
  policy_definition_id = local.builtin.require_tag_on_rg
  enforce              = var.enforce

  parameters = jsonencode({
    tagName = { value = each.value }
  })

  non_compliance_message {
    content = "Resource groups must have the '${each.value}' tag."
  }
}

resource "azurerm_subscription_policy_assignment" "deny_public_ip_on_nic" {
  count = var.deny_public_ip_on_nic ? 1 : 0

  name                 = "${var.name_prefix}-deny-nic-public-ip"
  display_name         = "Network interfaces should not have public IPs"
  subscription_id      = var.subscription_id
  policy_definition_id = local.builtin.deny_public_ip_on_nic
  enforce              = var.enforce

  non_compliance_message {
    content = "Public IPs on network interfaces are not allowed. Use Azure Bastion or a load balancer."
  }
}

resource "azurerm_subscription_policy_assignment" "key_vault_deletion_protection" {
  name                 = "${var.name_prefix}-kv-deletion-protection"
  display_name         = "Key vaults should have deletion protection enabled"
  subscription_id      = var.subscription_id
  policy_definition_id = local.builtin.key_vault_deletion_protection
  enforce              = var.enforce

  parameters = jsonencode({
    effect = { value = var.key_vault_deletion_protection_effect }
  })

  non_compliance_message {
    content = "Key vaults must have purge protection enabled."
  }
}
