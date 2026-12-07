# Plan-only tests with a mocked provider: no Azure connection needed.

mock_provider "azurerm" {}

variables {
  name_prefix       = "cnt"
  subscription_ids  = ["00000000-0000-0000-0000-000000000001", "00000000-0000-0000-0000-000000000002"]
  allowed_locations = ["eastus2", "centralus"]
  policy_mode       = "enforce"
}

run "assigns_every_policy_to_every_subscription" {
  command = plan

  assert {
    # 11 base policies + 4 tag policies + benchmark = 16, times 2 subscriptions.
    condition     = length(azurerm_subscription_policy_assignment.this) == 32
    error_message = "Expected 16 policies on each of the 2 subscriptions."
  }

  assert {
    condition     = length(azurerm_management_group_policy_assignment.this) == 0
    error_message = "No management group was given, so nothing should be assigned there."
  }

  assert {
    condition     = alltrue([for a in azurerm_subscription_policy_assignment.this : a.enforce])
    error_message = "enforce mode must set enforcement on every assignment."
  }
}

run "management_group_scope_replaces_subscription_scope" {
  command = plan

  variables {
    management_group_id = "contoso-landingzones"
  }

  assert {
    condition     = length(azurerm_management_group_policy_assignment.this) == 16 && length(azurerm_subscription_policy_assignment.this) == 0
    error_message = "With a management group, policies are assigned once there."
  }

  assert {
    condition     = alltrue([for k, a in azurerm_management_group_policy_assignment.this : length(a.name) <= 24])
    error_message = "Management group assignment names are limited to 24 characters."
  }
}

run "audit_only_does_not_enforce" {
  command = plan

  variables {
    policy_mode               = "audit-only"
    assign_security_benchmark = false
  }

  assert {
    condition     = alltrue([for a in azurerm_subscription_policy_assignment.this : !a.enforce]) && length(azurerm_subscription_policy_assignment.this) == 30
    error_message = "audit-only must set DoNotEnforce, and the benchmark must be skippable."
  }
}

run "allowed_locations_parameter_is_passed" {
  command = plan

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["00000000-0000-0000-0000-000000000001/loc"].parameters).listOfAllowedLocations.value == ["eastus2", "centralus"]
    error_message = "Allowed locations must reach the policy parameter."
  }
}
