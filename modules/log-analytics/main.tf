# Central Log Analytics workspace.
# Other modules send their diagnostic logs here through
# azurerm_monitor_diagnostic_setting (see the key-vault module for the pattern).

resource "azurerm_log_analytics_workspace" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = var.retention_in_days
  daily_quota_gb      = var.daily_quota_gb

  # Only Entra ID (RBAC) access, no shared workspace keys for queries.
  local_authentication_enabled = false

  tags = var.tags

  lifecycle {
    precondition {
      condition     = !var.export_activity_log || var.subscription_id != null
      error_message = "subscription_id is required when export_activity_log is true."
    }
  }
}

# Diagnostic-settings pattern, applied to the subscription itself:
# every create, update, delete and policy decision lands in the workspace,
# which gives the audit trail that portal-built environments did not have.
resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  count = var.export_activity_log ? 1 : 0

  name                       = "diag-activity-to-${var.name}"
  target_resource_id         = var.subscription_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  enabled_log {
    category = "Administrative"
  }

  enabled_log {
    category = "Security"
  }

  enabled_log {
    category = "Policy"
  }

  enabled_log {
    category = "ServiceHealth"
  }
}
