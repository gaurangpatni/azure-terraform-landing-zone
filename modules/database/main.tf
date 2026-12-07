# The data tier, shared by all three patterns: Azure SQL, PostgreSQL flexible
# server or Cosmos DB. Every option:
# - has public network access turned off and is reached by a private endpoint
# - uses Microsoft Entra ID sign-in only (no passwords stored anywhere)
# - sends its logs to the platform Log Analytics workspace
# - is zone redundant in prod

locals {
  is_prod = var.environment == "prod"

  sql_sku = {
    small  = "GP_S_Gen5_1" # serverless, pauses when idle
    medium = "GP_Gen5_2"
    large  = "GP_Gen5_4"
  }
  postgresql_sku = {
    small  = "B_Standard_B1ms" # burstable; no zone-redundant HA on this tier
    medium = "GP_Standard_D2ds_v5"
    large  = "GP_Standard_D4ds_v5"
  }

  # Private endpoint target ("group ID") and DNS zone key for each engine.
  endpoint = {
    sqlserver  = { group = "sqlServer", zone = "sqlserver" }
    postgresql = { group = "postgresqlServer", zone = "postgresql" }
    cosmosdb   = { group = "Sql", zone = "cosmosdb" }
  }

  server_id = {
    sqlserver  = try(azurerm_mssql_server.this[0].id, null)
    postgresql = try(azurerm_postgresql_flexible_server.this[0].id, null)
    cosmosdb   = try(azurerm_cosmosdb_account.this[0].id, null)
  }

  # Resources that send logs (the server itself for PostgreSQL and Cosmos DB,
  # the database for Azure SQL).
  log_target = {
    sqlserver  = try(azurerm_mssql_database.this[0].id, null)
    postgresql = local.server_id.postgresql
    cosmosdb   = local.server_id.cosmosdb
  }
}

data "azurerm_client_config" "current" {}

# ---------- Azure SQL ----------

resource "azurerm_mssql_server" "this" {
  count = var.engine == "sqlserver" ? 1 : 0

  name                          = var.names.sql_server
  location                      = var.location
  resource_group_name           = var.resource_group_name
  version                       = "12.0"
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  # Built-in vulnerability scanning that needs no storage account.
  express_vulnerability_assessment_enabled = true
  tags                                     = var.tags

  #checkov:skip=CKV2_AZURE_2:Express vulnerability assessment is on; the storage-account variant this check wants is the older method.
  #checkov:skip=CKV2_AZURE_45:The private endpoint is azurerm_private_endpoint.this below (Checkov cannot follow the engine map).
  #checkov:skip=CKV_AZURE_24:Audit logs go to Log Analytics; retention is log_retention_days on the Platform sheet.

  azuread_administrator {
    login_username              = "app-admins"
    object_id                   = var.admin_group_object_id
    azuread_authentication_only = true
  }

  identity {
    type = "SystemAssigned"
  }
}

# Auditing to Log Analytics: turn it on for the server, then route the
# audit category of the master database to the workspace.
resource "azurerm_mssql_server_extended_auditing_policy" "this" {
  count = var.engine == "sqlserver" ? 1 : 0

  server_id              = azurerm_mssql_server.this[0].id
  log_monitoring_enabled = true
}

resource "azurerm_monitor_diagnostic_setting" "sql_audit" {
  count = var.engine == "sqlserver" ? 1 : 0

  name                           = "audit-to-log-analytics"
  target_resource_id             = "${azurerm_mssql_server.this[0].id}/databases/master"
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }

  depends_on = [azurerm_mssql_server_extended_auditing_policy.this]
}

resource "azurerm_mssql_database" "this" {
  count = var.engine == "sqlserver" ? 1 : 0

  name                        = "appdb"
  server_id                   = azurerm_mssql_server.this[0].id
  sku_name                    = local.sql_sku[var.size]
  zone_redundant              = local.is_prod
  auto_pause_delay_in_minutes = var.size == "small" ? 60 : null
  min_capacity                = var.size == "small" ? 0.5 : null
  storage_account_type        = local.is_prod ? "Zone" : "Local"
  tags                        = var.tags

  short_term_retention_policy {
    retention_days = local.is_prod ? 14 : 7
  }
}

# ---------- PostgreSQL flexible server ----------

resource "azurerm_postgresql_flexible_server" "this" {
  count = var.engine == "postgresql" ? 1 : 0

  name                          = var.names.postgresql
  location                      = var.location
  resource_group_name           = var.resource_group_name
  version                       = "16"
  sku_name                      = local.postgresql_sku[var.size]
  storage_mb                    = 32768
  auto_grow_enabled             = true
  backup_retention_days         = local.is_prod ? 14 : 7
  public_network_access_enabled = false
  tags                          = var.tags

  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = data.azurerm_client_config.current.tenant_id
  }

  dynamic "high_availability" {
    for_each = local.is_prod && var.size != "small" ? [1] : []
    content {
      mode = "ZoneRedundant"
    }
  }

  #checkov:skip=CKV2_AZURE_57:The private endpoint is azurerm_private_endpoint.this below (Checkov cannot follow the engine map).

  lifecycle {
    # Azure picks the zone; failover can swap it. Not a real change.
    ignore_changes = [zone, high_availability[0].standby_availability_zone]
  }
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "this" {
  count = var.engine == "postgresql" ? 1 : 0

  server_name         = azurerm_postgresql_flexible_server.this[0].name
  resource_group_name = var.resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  object_id           = var.admin_group_object_id
  principal_name      = "app-admins"
  principal_type      = "Group"
}

# ---------- Cosmos DB (NoSQL API) ----------

resource "azurerm_cosmosdb_account" "this" {
  count = var.engine == "cosmosdb" ? 1 : 0

  name                          = var.names.cosmosdb
  location                      = var.location
  resource_group_name           = var.resource_group_name
  offer_type                    = "Standard"
  kind                          = "GlobalDocumentDB"
  public_network_access_enabled = false
  local_authentication_enabled  = false
  minimal_tls_version           = "Tls12"
  tags                          = var.tags

  # Serverless outside prod: pay per request, nothing when idle.
  dynamic "capabilities" {
    for_each = local.is_prod ? [] : ["EnableServerless"]
    content {
      name = capabilities.value
    }
  }

  consistency_policy {
    consistency_level = "Session"
  }

  geo_location {
    location          = var.location
    failover_priority = 0
    zone_redundant    = local.is_prod
  }

  backup {
    type = "Continuous"
    tier = "Continuous7Days"
  }
}

resource "azurerm_cosmosdb_sql_database" "this" {
  count = var.engine == "cosmosdb" ? 1 : 0

  name                = "appdb"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.this[0].name
}

# Data-plane access for the app identities. Built-in role
# "Cosmos DB Built-in Data Contributor" has the fixed ID ...0002.
resource "azurerm_cosmosdb_sql_role_assignment" "app" {
  for_each = var.engine == "cosmosdb" ? var.app_principal_ids : {}

  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.this[0].name
  role_definition_id  = "${azurerm_cosmosdb_account.this[0].id}/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002"
  principal_id        = each.value
  scope               = azurerm_cosmosdb_account.this[0].id
}

# ---------- Private endpoint and logs (all engines) ----------

resource "azurerm_private_endpoint" "this" {
  name                = "${var.names.private_endpoint}-${var.engine}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "${var.engine}-connection"
    private_connection_resource_id = local.server_id[var.engine]
    subresource_names              = [local.endpoint[var.engine].group]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_ids[local.endpoint[var.engine].zone]]
  }
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  name                           = "to-log-analytics"
  target_resource_id             = local.log_target[var.engine]
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }
}
