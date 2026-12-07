# Serverless pattern: an Azure Functions app on the Flex Consumption plan.
#
#   callers in the landing zone -> function app (private endpoint)
#         -> Cosmos DB / storage (private endpoints)
#
# Flex Consumption is Microsoft's current serverless plan with VNet support.
# Its outbound subnet must be delegated to Microsoft.App/environments and used
# for nothing else (the converter's layout does that). Storage is reached with
# the managed identity only: shared keys are turned off.

locals {
  is_prod = var.environment == "prod"

  memory_mb = { small = 2048, medium = 2048, large = 4096 }
  max_scale = { small = 40, medium = 100, large = 200 }

  # Storage services the Functions host uses, each with its own private endpoint.
  storage_endpoints = {
    blob  = "Storage Blob Data Owner"
    queue = "Storage Queue Data Contributor"
    table = "Storage Table Data Contributor"
  }

  identity_settings = {
    AzureWebJobsStorage__accountName = azurerm_storage_account.this.name
    AzureWebJobsStorage__credential  = "managedidentity"
    AzureWebJobsStorage__clientId    = azurerm_user_assigned_identity.this.client_id
  }
  cosmos_settings = var.database_endpoint == "" ? {} : {
    COSMOS__accountEndpoint = var.database_endpoint
    COSMOS__credential      = "managedidentity"
    COSMOS__clientId        = azurerm_user_assigned_identity.this.client_id
  }
}

resource "azurerm_user_assigned_identity" "this" {
  name                = "${var.names.identity_prefix}-func"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_storage_account" "this" {
  name                            = var.names.storage_account
  location                        = var.location
  resource_group_name             = var.resource_group_name
  account_tier                    = "Standard"
  account_replication_type        = local.is_prod ? "ZRS" : "LRS"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false
  public_network_access_enabled   = false
  local_user_enabled              = false
  tags                            = var.tags

  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys. Customer-managed keys can be added per app if its data classification needs them.
  #checkov:skip=CKV_AZURE_33:Classic queue logging replaced by the diagnostic settings below (sent to Log Analytics).

  blob_properties {
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }
}

# Created through the management plane (storage_account_id), so it works
# even though the account has no public endpoint.
resource "azurerm_storage_container" "deployments" {
  name                  = "deployments"
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"

  #checkov:skip=CKV2_AZURE_21:Blob access is logged through the diagnostic setting on the blob service below.
}

# Storage access logs (read, write, delete) for each service the Functions host uses.
resource "azurerm_monitor_diagnostic_setting" "storage" {
  for_each = local.storage_endpoints

  name                           = "to-log-analytics"
  target_resource_id             = "${azurerm_storage_account.this.id}/${each.key}Services/default"
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }
}

resource "azurerm_role_assignment" "storage" {
  for_each = local.storage_endpoints

  scope                = azurerm_storage_account.this.id
  role_definition_name = each.value
  principal_id         = azurerm_user_assigned_identity.this.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_private_endpoint" "storage" {
  for_each = local.storage_endpoints

  name                = "${var.names.private_endpoint}-st-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_ids["data"]
  tags                = var.tags

  private_service_connection {
    name                           = "st-${each.key}-connection"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = [each.key]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_ids[each.key]]
  }
}

resource "azurerm_service_plan" "this" {
  name                = var.names.service_plan
  location            = var.location
  resource_group_name = var.resource_group_name
  os_type             = "Linux"
  sku_name            = "FC1"
  tags                = var.tags

  #checkov:skip=CKV_AZURE_212:Flex Consumption scales instances itself (0 to maximum_instance_count); there is no fixed count.
  #checkov:skip=CKV_AZURE_225:Zone redundancy is not turned on for Flex Consumption apps yet; listed as a known gap in ADR 0005.
}

resource "azurerm_function_app_flex_consumption" "this" {
  name                              = var.names.function_app
  location                          = var.location
  resource_group_name               = var.resource_group_name
  service_plan_id                   = azurerm_service_plan.this.id
  runtime_name                      = "python"
  runtime_version                   = "3.11"
  instance_memory_in_mb             = local.memory_mb[var.size]
  maximum_instance_count            = local.max_scale[var.size]
  storage_container_type            = "blobContainer"
  storage_container_endpoint        = "${azurerm_storage_account.this.primary_blob_endpoint}${azurerm_storage_container.deployments.name}"
  storage_authentication_type       = "UserAssignedIdentity"
  storage_user_assigned_identity_id = azurerm_user_assigned_identity.this.id
  virtual_network_subnet_id         = var.subnet_ids["functions"]
  public_network_access_enabled     = false
  https_only                        = true
  tags                              = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.this.id]
  }

  site_config {
    minimum_tls_version                    = "1.2"
    application_insights_connection_string = var.app_insights_connection_string
  }

  app_settings = merge(local.identity_settings, local.cosmos_settings, {
    APPLICATIONINSIGHTS_AUTHENTICATION_STRING = "ClientId=${azurerm_user_assigned_identity.this.client_id};Authorization=AAD"
  })

  depends_on = [azurerm_role_assignment.storage, azurerm_private_endpoint.storage]
}

resource "azurerm_private_endpoint" "function" {
  name                = "${var.names.private_endpoint}-func"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_ids["data"]
  tags                = var.tags

  private_service_connection {
    name                           = "func-connection"
    private_connection_resource_id = azurerm_function_app_flex_consumption.this.id
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_ids["sites"]]
  }
}

resource "azurerm_monitor_diagnostic_setting" "function" {
  name                           = "to-log-analytics"
  target_resource_id             = azurerm_function_app_flex_consumption.this.id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }
}
