# PaaS pattern: a web app and an API app on one Linux App Service plan.
#
#   users -> [Application Gateway WAF] -> web app (private endpoint)
#         -> API app (private endpoint) -> database private endpoint
#
# Both apps: no public network access, HTTPS only, TLS 1.2+, FTP and basic
# publishing credentials off, all outbound traffic through the spoke (VNet
# integration), one managed identity for database and Key Vault access.

locals {
  is_prod = var.environment == "prod"

  # Premium v3 in prod: needed for zone redundancy. Basic elsewhere: cheapest
  # tier that still supports VNet integration and private endpoints.
  plan_sku = local.is_prod ? {
    small  = "P0v3"
    medium = "P1v3"
    large  = "P2v3"
    } : {
    small  = "B1"
    medium = "B2"
    large  = "B3"
  }

  apps = {
    web = { settings = { API_BASE_URL = "https://${var.names.web_app}-api.azurewebsites.net" } }
    api = { settings = { DATABASE_HOST = var.database_endpoint } }
  }
}

resource "azurerm_user_assigned_identity" "this" {
  name                = "${var.names.identity_prefix}-app"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_service_plan" "this" {
  name                   = var.names.service_plan
  location               = var.location
  resource_group_name    = var.resource_group_name
  os_type                = "Linux"
  sku_name               = local.plan_sku[var.size]
  worker_count           = var.instance_count
  zone_balancing_enabled = local.is_prod
  tags                   = var.tags
}

resource "azurerm_linux_web_app" "this" {
  for_each = local.apps

  name                                           = "${var.names.web_app}-${each.key}"
  location                                       = var.location
  resource_group_name                            = var.resource_group_name
  service_plan_id                                = azurerm_service_plan.this.id
  https_only                                     = true
  public_network_access_enabled                  = false
  virtual_network_subnet_id                      = var.subnet_ids["integration"]
  client_affinity_enabled                        = false
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  key_vault_reference_identity_id                = azurerm_user_assigned_identity.this.id
  tags                                           = merge(var.tags, { tier = each.key })

  #checkov:skip=CKV_AZURE_13:Apps are private (no public network access). The app team adds Easy Auth with its own identity provider.
  #checkov:skip=CKV_AZURE_17:Client certificates would block normal browser users; mutual TLS is an app-specific choice.
  #checkov:skip=CKV_AZURE_88:The apps keep no files on disk, so no Azure Files share is mounted.

  logs {
    detailed_error_messages = true
    failed_request_tracing  = true

    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 35
      }
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.this.id]
  }

  site_config {
    always_on                         = true
    ftps_state                        = "Disabled"
    minimum_tls_version               = "1.2"
    scm_minimum_tls_version           = "1.2"
    http2_enabled                     = true
    vnet_route_all_enabled            = true
    health_check_path                 = "/"
    health_check_eviction_time_in_min = 5

    application_stack {
      node_version = "20-lts"
    }

    # Recycle a worker that keeps failing: 20 server errors in 5 minutes.
    auto_heal_setting {
      action {
        action_type                    = "Recycle"
        minimum_process_execution_time = "00:01:00"
      }
      trigger {
        status_code {
          status_code_range = "500-599"
          count             = 20
          interval          = "00:05:00"
        }
      }
    }
  }

  app_settings = merge(each.value.settings, {
    AZURE_CLIENT_ID                           = azurerm_user_assigned_identity.this.client_id
    APPLICATIONINSIGHTS_CONNECTION_STRING     = var.app_insights_connection_string
    APPLICATIONINSIGHTS_AUTHENTICATION_STRING = "ClientId=${azurerm_user_assigned_identity.this.client_id};Authorization=AAD"
  })
}

resource "azurerm_private_endpoint" "app" {
  for_each = local.apps

  name                = "${var.names.private_endpoint}-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_ids["data"]
  tags                = var.tags

  private_service_connection {
    name                           = "${each.key}-connection"
    private_connection_resource_id = azurerm_linux_web_app.this[each.key].id
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_ids["sites"]]
  }
}

resource "azurerm_monitor_diagnostic_setting" "app" {
  for_each = local.apps

  name                           = "to-log-analytics"
  target_resource_id             = azurerm_linux_web_app.this[each.key].id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }
}
