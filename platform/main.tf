# Platform landing zone: deployed once, shared by every app.
#   rg-<org>-mgmt-platform-<region>  Log Analytics, alerts, budget
#   rg-<org>-hub-platform-<region>   hub network, firewall, bastion, private DNS
# plus Azure Policy guardrails and activity-log collection on every subscription.

locals {
  production    = var.cost_profile == "production"
  subscriptions = toset(concat([var.platform_subscription_id], var.app_subscription_ids))
  tags          = merge(var.tags, { managed-by = "terraform" })
}

module "hub_names" {
  source = "../modules/naming"

  org_prefix      = var.org_prefix
  app             = "hub"
  environment     = "platform"
  location        = var.location
  subscription_id = var.platform_subscription_id
}

module "mgmt_names" {
  source = "../modules/naming"

  org_prefix      = var.org_prefix
  app             = "mgmt"
  environment     = "platform"
  location        = var.location
  subscription_id = var.platform_subscription_id
}

resource "azurerm_resource_group" "mgmt" {
  name     = module.mgmt_names.names.resource_group
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "hub" {
  name     = module.hub_names.names.resource_group
  location = var.location
  tags     = local.tags
}

# ---------- Management: logs, alerts, cost ----------

resource "azurerm_log_analytics_workspace" "this" {
  name                         = module.mgmt_names.names.log_analytics
  location                     = var.location
  resource_group_name          = azurerm_resource_group.mgmt.name
  sku                          = "PerGB2018"
  retention_in_days            = var.log_retention_days
  local_authentication_enabled = false
  tags                         = local.tags
}

# Who did what, on every subscription, kept with the other logs.
resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  for_each = local.subscriptions

  name                       = "activity-to-log-analytics"
  target_resource_id         = "/subscriptions/${each.value}"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  dynamic "enabled_log" {
    for_each = ["Administrative", "Security", "Policy", "Alert", "ServiceHealth", "ResourceHealth"]
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_monitor_action_group" "platform" {
  name                = module.mgmt_names.names.action_group
  resource_group_name = azurerm_resource_group.mgmt.name
  short_name          = "platform"
  tags                = local.tags

  email_receiver {
    name                    = "platform-team"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

resource "azurerm_consumption_budget_subscription" "platform" {
  name            = module.mgmt_names.names.budget
  subscription_id = "/subscriptions/${var.platform_subscription_id}"
  amount          = var.budget_monthly
  time_grain      = "Monthly"

  time_period {
    start_date = "${formatdate("YYYY-MM", plantimestamp())}-01T00:00:00Z"
  }

  filter {
    dimension {
      name   = "ResourceGroupName"
      values = [azurerm_resource_group.mgmt.name, azurerm_resource_group.hub.name]
    }
  }

  notification {
    threshold      = 80
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_groups = [azurerm_monitor_action_group.platform.id]
  }

  notification {
    threshold      = 100
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_groups = [azurerm_monitor_action_group.platform.id]
  }

  lifecycle {
    # The start month is fixed at creation; later plans must not move it.
    ignore_changes = [time_period]
  }
}

# ---------- Connectivity ----------

module "hub" {
  source = "../modules/hub"

  names                      = module.hub_names.names
  location                   = var.location
  resource_group_id          = azurerm_resource_group.hub.id
  resource_group_name        = azurerm_resource_group.hub.name
  address_space              = var.hub.address_space
  subnets                    = var.hub.subnets
  spoke_address_pool         = var.spoke_address_pool
  private_dns_zones          = var.private_dns_zones
  firewall_enabled           = local.production
  bastion_enabled            = local.production
  zones                      = local.production ? ["1", "2", "3"] : []
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  tags                       = local.tags
}

# ---------- Governance ----------

module "governance" {
  source = "../modules/governance"

  name_prefix         = var.org_prefix
  management_group_id = var.management_group_id
  subscription_ids    = local.subscriptions
  allowed_locations   = var.allowed_locations
  policy_mode         = var.policy_mode
}
