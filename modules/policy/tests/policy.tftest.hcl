# Unit tests with a mocked azurerm provider: no Azure login needed.

mock_provider "azurerm" {}

variables {
  subscription_id   = "/subscriptions/00000000-0000-0000-0000-000000000000"
  name_prefix       = "pa-lz-platform"
  allowed_locations = ["eastus2", "centralus"]
}

run "one_tag_assignment_per_required_tag" {
  command = plan

  assert {
    condition     = length(azurerm_subscription_policy_assignment.require_tag_on_rg) == 4
    error_message = "Expected one tag assignment per mandatory tag."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.require_tag_on_rg["cost-centre"].parameters).tagName.value == "cost-centre"
    error_message = "tagName parameter not passed through."
  }
}

run "allowed_locations_parameter" {
  command = plan

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.allowed_locations.parameters).listOfAllowedLocations.value == ["eastus2", "centralus"]
    error_message = "listOfAllowedLocations parameter not passed through."
  }

  assert {
    condition     = endswith(azurerm_subscription_policy_assignment.allowed_locations.policy_definition_id, "e56962a6-4747-49cd-b67b-bf8b01975c4c")
    error_message = "Allowed locations must use the built-in definition."
  }
}

run "enforced_by_default" {
  command = plan

  assert {
    condition     = azurerm_subscription_policy_assignment.allowed_locations.enforce == true
    error_message = "Assignments must be enforced by default."
  }

  assert {
    condition     = length(azurerm_subscription_policy_assignment.deny_public_ip_on_nic) == 1
    error_message = "Public IP on NIC deny should be on by default."
  }
}

run "audit_only_mode" {
  command = plan

  variables {
    enforce               = false
    deny_public_ip_on_nic = false
  }

  assert {
    condition     = alltrue([for a in azurerm_subscription_policy_assignment.require_tag_on_rg : a.enforce == false])
    error_message = "enforce = false must switch every assignment to DoNotEnforce."
  }

  assert {
    condition     = length(azurerm_subscription_policy_assignment.deny_public_ip_on_nic) == 0
    error_message = "NIC public IP assignment should be removable."
  }
}

run "rejects_empty_locations" {
  command = plan

  variables {
    allowed_locations = []
  }

  expect_failures = [var.allowed_locations]
}

run "rejects_bad_effect" {
  command = plan

  variables {
    key_vault_deletion_protection_effect = "Block"
  }

  expect_failures = [var.key_vault_deletion_protection_effect]
}
