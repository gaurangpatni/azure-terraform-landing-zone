# Unit tests with a mocked azurerm provider: no Azure login needed.

# Computed IDs get realistic values so the provider's ID format checks pass.
mock_provider "azurerm" {
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
    }
  }
}

variables {
  name                = "log-lz-platform-eus2-001"
  resource_group_name = "rg-lz-platform-eus2-management"
  location            = "eastus2"
  subscription_id     = "/subscriptions/00000000-0000-0000-0000-000000000000"
  tags = {
    environment = "platform"
  }
}

run "defaults_are_cost_safe" {
  command = plan

  assert {
    condition     = azurerm_log_analytics_workspace.this.retention_in_days == 30
    error_message = "Default retention should be 30 days (included in the ingestion price)."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.local_authentication_enabled == false
    error_message = "Shared-key access must be disabled."
  }
}

run "activity_log_exported_by_default" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.activity_log) == 1
    error_message = "Activity Log export should be on by default."
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.activity_log[0].target_resource_id == var.subscription_id
    error_message = "Activity Log diagnostic setting must target the subscription."
  }
}

run "activity_log_export_can_be_disabled" {
  command = plan

  variables {
    export_activity_log = false
    subscription_id     = null
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.activity_log) == 0
    error_message = "No diagnostic setting expected when export is off."
  }
}

run "rejects_short_retention" {
  command = plan

  variables {
    retention_in_days = 7
  }

  expect_failures = [var.retention_in_days]
}

run "requires_subscription_when_exporting" {
  command = plan

  variables {
    subscription_id = null
  }

  expect_failures = [azurerm_log_analytics_workspace.this]
}
