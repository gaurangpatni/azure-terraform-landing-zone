# Azure Policy guardrails for the whole landing zone.
#
# Only Microsoft built-in definitions are used (IDs checked against the
# Azure/azure-policy repository), so there is no custom policy JSON to maintain.
# Assigned at a management group when one is given; otherwise at every
# subscription the landing zone uses (platform + app subscriptions).
#
# policy_mode = "audit-only" sets enforcement to DoNotEnforce: Azure still
# evaluates every resource and reports non-compliance, but blocks nothing.
# That is Microsoft's recommended way to roll guardrails out safely.

locals {
  definition = "/providers/Microsoft.Authorization/policyDefinitions"

  # key => definition and parameters. Keys are short because management group
  # assignment names are limited to 24 characters.
  base_policies = {
    "loc" = {
      id      = "${local.definition}/e56962a6-4747-49cd-b67b-bf8b01975c4c"
      display = "Allowed locations"
      message = "Resources must be created in: ${join(", ", var.allowed_locations)}."
      params  = { listOfAllowedLocations = { value = var.allowed_locations } }
    }
    "loc-rg" = {
      id      = "${local.definition}/e765b5de-1225-4ba3-bd56-1ac6695af988"
      display = "Allowed locations for resource groups"
      message = "Resource groups must be created in: ${join(", ", var.allowed_locations)}."
      params  = { listOfAllowedLocations = { value = var.allowed_locations } }
    }
    "nic-no-pip" = {
      id      = "${local.definition}/83a86a26-fd1f-447c-b59d-e51f44264114"
      display = "Network interfaces should not have public IPs"
      message = "Use Azure Bastion or Application Gateway instead of public IPs on NICs."
      params  = {}
    }
    "kv-purge" = {
      id      = "${local.definition}/0b60c0b2-2dc2-4e1c-b5c9-abbed971de53"
      display = "Key vaults should have deletion protection enabled"
      message = "Key vaults must have purge protection enabled."
      params  = { effect = { value = "Deny" } }
    }
    "st-no-public" = {
      id      = "${local.definition}/4fa4b6c0-31ca-4c0d-b10d-24b96f62a751"
      display = "Storage account public access should be disallowed"
      message = "Storage accounts must not allow anonymous blob access."
      params  = { effect = { value = "Deny" } }
    }
    "st-https" = {
      id      = "${local.definition}/404c3081-a854-4457-ae30-26a93ef643f9"
      display = "Secure transfer to storage accounts should be enabled"
      message = "Storage accounts must accept HTTPS only."
      params  = { effect = { value = "Deny" } }
    }
    "sql-no-public" = {
      id      = "${local.definition}/1b8ca024-1d5c-4dec-8995-b1a932b41780"
      display = "Public network access on Azure SQL Database should be disabled"
      message = "Azure SQL must be reached through a private endpoint."
      params  = { effect = { value = "Deny" } }
    }
    "psql-no-public" = {
      id      = "${local.definition}/5e1de0e3-42cb-4ebc-a86d-61d0c619ca48"
      display = "Public network access should be disabled for PostgreSQL flexible servers"
      message = "PostgreSQL must be reached through a private endpoint."
      params  = { effect = { value = "Deny" } }
    }
    "cosmos-no-public" = {
      id      = "${local.definition}/797b37f7-06b8-444c-b1ad-fc62867f335a"
      display = "Azure Cosmos DB should disable public network access"
      message = "Cosmos DB must be reached through a private endpoint."
      params  = { effect = { value = "Deny" } }
    }
    "app-https" = {
      id      = "${local.definition}/a4af4a39-4135-47fb-b175-47fbdf85311d"
      display = "App Service apps should only be accessible over HTTPS"
      message = "Web apps must set httpsOnly."
      params  = { effect = { value = "Deny" } }
    }
    "func-https" = {
      id      = "${local.definition}/6d555dd1-86f2-4f1c-8ed7-5abae7c6cbab"
      display = "Function apps should only be accessible over HTTPS"
      message = "Function apps must set httpsOnly."
      params  = { effect = { value = "Deny" } }
    }
  }

  # One "Require a tag on resource groups" assignment per mandatory tag.
  tag_policies = {
    for tag in var.required_tags : "tag-${substr(replace(tag, "-", ""), 0, 10)}" => {
      id      = "${local.definition}/96670d01-0a4d-4649-9c89-2d3abc0a5025"
      display = "Require tag '${tag}' on resource groups"
      message = "Resource groups must have the '${tag}' tag."
      params  = { tagName = { value = tag } }
    }
  }

  # Microsoft cloud security benchmark: audit-only initiative (it never denies).
  benchmark = {
    for k, v in {
      "mcsb" = {
        id      = "/providers/Microsoft.Authorization/policySetDefinitions/1f3afdf9-d0c9-4c3d-847f-89da613e70a8"
        display = "Microsoft cloud security benchmark"
        message = "See Defender for Cloud > Regulatory compliance for the failing controls."
        params  = {}
      }
    } : k => v if var.assign_security_benchmark
  }

  policies = merge(local.base_policies, local.tag_policies, local.benchmark)

  use_mg = var.management_group_id != ""

  # Nested map flattened to one entry per (subscription, policy) pair.
  subscription_assignments = {
    for pair in setproduct(var.subscription_ids, keys(local.policies)) :
    "${pair[0]}/${pair[1]}" => { subscription_id = pair[0], key = pair[1] } if !local.use_mg
  }
}

resource "azurerm_management_group_policy_assignment" "this" {
  for_each = { for k, v in local.policies : k => v if local.use_mg }

  name                 = "${var.name_prefix}-${each.key}"
  display_name         = each.value.display
  management_group_id  = "/providers/Microsoft.Management/managementGroups/${var.management_group_id}"
  policy_definition_id = each.value.id
  enforce              = var.policy_mode == "enforce"
  parameters           = length(each.value.params) > 0 ? jsonencode(each.value.params) : null

  non_compliance_message {
    content = each.value.message
  }
}

resource "azurerm_subscription_policy_assignment" "this" {
  for_each = local.subscription_assignments

  name                 = "${var.name_prefix}-${each.value.key}"
  display_name         = local.policies[each.value.key].display
  subscription_id      = "/subscriptions/${each.value.subscription_id}"
  policy_definition_id = local.policies[each.value.key].id
  enforce              = var.policy_mode == "enforce"
  parameters           = length(local.policies[each.value.key].params) > 0 ? jsonencode(local.policies[each.value.key].params) : null

  non_compliance_message {
    content = local.policies[each.value.key].message
  }
}
