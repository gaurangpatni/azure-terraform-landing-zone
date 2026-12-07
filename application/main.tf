# Application landing zone: everything one app needs, in one resource group,
# deployed from one generated tfvars file with its own state file.
#
#   resource group + RBAC + budget
#   spoke network (peered to the hub, routed through the firewall)
#   Key Vault + Application Insights
#   database (optional) + one of three compute patterns + optional WAF ingress

locals {
  is_prod    = var.app.environment == "prod"
  production = var.platform.cost_profile == "production"
  zones      = local.is_prod ? ["1", "2", "3"] : []
  public     = var.app.public_ingress == "appgw-waf"
  pattern    = var.app.pattern
  tags       = merge(var.tags, { managed-by = "terraform", pattern = local.pattern })

  dns_zone_ids = { for k, z in data.azurerm_private_dns_zone.this : k => z.id }

  # The identity the running app uses, whichever pattern it is.
  app_principal_id = {
    iaas       = try(module.iaas[0].principal_id, null)
    paas       = try(module.paas[0].principal_id, null)
    serverless = try(module.serverless[0].principal_id, null)
  }[local.pattern]

  database_endpoint = var.app.database == "none" ? "" : module.database[0].endpoint
}

module "names" {
  source = "../modules/naming"

  org_prefix      = var.platform.org_prefix
  app             = var.app.name
  environment     = var.app.environment
  location        = var.platform.location
  subscription_id = var.app.subscription_id
}

module "hub_names" {
  source = "../modules/naming"

  org_prefix      = var.platform.org_prefix
  app             = "hub"
  environment     = "platform"
  location        = var.platform.location
  subscription_id = var.platform.subscription_id
}

module "mgmt_names" {
  source = "../modules/naming"

  org_prefix      = var.platform.org_prefix
  app             = "mgmt"
  environment     = "platform"
  location        = var.platform.location
  subscription_id = var.platform.subscription_id
}

# ---------- Look up the platform (found by name, no shared state needed) ----------

data "azurerm_client_config" "current" {}

data "azurerm_virtual_network" "hub" {
  provider            = azurerm.platform
  name                = module.hub_names.names.virtual_network
  resource_group_name = module.hub_names.names.resource_group
}

data "azurerm_log_analytics_workspace" "platform" {
  provider            = azurerm.platform
  name                = module.mgmt_names.names.log_analytics
  resource_group_name = module.mgmt_names.names.resource_group
}

data "azurerm_private_dns_zone" "this" {
  for_each = var.private_dns_zones
  provider = azurerm.platform

  name                = each.value
  resource_group_name = module.hub_names.names.resource_group
}

data "azurerm_firewall" "hub" {
  count    = local.production ? 1 : 0
  provider = azurerm.platform

  name                = module.hub_names.names.firewall
  resource_group_name = module.hub_names.names.resource_group
}

# ---------- Resource group, access, cost ----------

resource "azurerm_resource_group" "this" {
  name     = module.names.names.resource_group
  location = var.platform.location
  tags     = local.tags
}

# The app team can change dev/test by hand; prod changes go through the pipeline.
resource "azurerm_role_assignment" "team" {
  scope                = azurerm_resource_group.this.id
  role_definition_name = local.is_prod ? "Reader" : "Contributor"
  principal_id         = var.app.admin_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "vm_login" {
  count = local.pattern == "iaas" ? 1 : 0

  scope                = azurerm_resource_group.this.id
  role_definition_name = local.is_prod ? "Virtual Machine User Login" : "Virtual Machine Administrator Login"
  principal_id         = var.app.admin_group_object_id
  principal_type       = "Group"
}

resource "azurerm_monitor_action_group" "app" {
  name                = module.names.names.action_group
  resource_group_name = azurerm_resource_group.this.name
  short_name          = substr(var.app.name, 0, 12)
  tags                = local.tags

  email_receiver {
    name                    = "app-owner"
    email_address           = var.app.alert_email
    use_common_alert_schema = true
  }
}

resource "azurerm_consumption_budget_resource_group" "this" {
  name              = module.names.names.budget
  resource_group_id = azurerm_resource_group.this.id
  amount            = var.app.budget_monthly
  time_grain        = "Monthly"

  time_period {
    start_date = "${formatdate("YYYY-MM", plantimestamp())}-01T00:00:00Z"
  }

  notification {
    threshold      = 80
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_groups = [azurerm_monitor_action_group.app.id]
  }

  notification {
    threshold      = 100
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_groups = [azurerm_monitor_action_group.app.id]
  }

  lifecycle {
    ignore_changes = [time_period]
  }
}

# ---------- Network ----------

module "spoke" {
  source = "../modules/spoke"
  providers = {
    azurerm          = azurerm
    azurerm.platform = azurerm.platform
  }

  names                      = module.names.names
  location                   = var.platform.location
  resource_group_id          = azurerm_resource_group.this.id
  resource_group_name        = azurerm_resource_group.this.name
  address_space              = var.network.address_space
  subnets                    = var.network.subnets
  public_ingress             = local.public
  hub_virtual_network_id     = data.azurerm_virtual_network.hub.id
  hub_address_space          = one(data.azurerm_virtual_network.hub.address_space)
  firewall_private_ip        = local.production ? data.azurerm_firewall.hub[0].ip_configuration[0].private_ip_address : null
  private_dns_zone_ids       = local.dns_zone_ids
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.platform.id
  tags                       = local.tags
}

# ---------- Shared app services: secrets and telemetry ----------

resource "azurerm_key_vault" "this" {
  name                          = module.names.names.key_vault
  location                      = var.platform.location
  resource_group_name           = azurerm_resource_group.this.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = local.is_prod ? 90 : 7
  public_network_access_enabled = false
  tags                          = local.tags

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }
}

resource "azurerm_private_endpoint" "key_vault" {
  name                = "${module.names.names.private_endpoint}-kv"
  location            = var.platform.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = module.spoke.subnet_ids["data"]
  tags                = local.tags

  private_service_connection {
    name                           = "kv-connection"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [local.dns_zone_ids["keyvault"]]
  }
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  name                           = "to-log-analytics"
  target_resource_id             = azurerm_key_vault.this.id
  log_analytics_workspace_id     = data.azurerm_log_analytics_workspace.platform.id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "audit"
  }
}

resource "azurerm_application_insights" "this" {
  name                         = "appi-${module.names.names.resource_group}"
  location                     = var.platform.location
  resource_group_name          = azurerm_resource_group.this.name
  workspace_id                 = data.azurerm_log_analytics_workspace.platform.id
  application_type             = "web"
  local_authentication_enabled = false
  tags                         = local.tags
}

resource "azurerm_role_assignment" "app_secrets" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = local.app_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "app_telemetry" {
  scope                = azurerm_application_insights.this.id
  role_definition_name = "Monitoring Metrics Publisher"
  principal_id         = local.app_principal_id
  principal_type       = "ServicePrincipal"
}

# ---------- Data tier ----------

module "database" {
  source = "../modules/database"
  count  = var.app.database == "none" ? 0 : 1

  engine                     = var.app.database
  size                       = var.app.compute_size
  environment                = var.app.environment
  names                      = module.names.names
  location                   = var.platform.location
  resource_group_name        = azurerm_resource_group.this.name
  subnet_id                  = module.spoke.subnet_ids["data"]
  private_dns_zone_ids       = local.dns_zone_ids
  admin_group_object_id      = var.app.admin_group_object_id
  app_principal_ids          = var.app.database == "cosmosdb" ? { app = local.app_principal_id } : {}
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.platform.id
  tags                       = local.tags
}

# ---------- Public entry point (optional) ----------

module "ingress" {
  source = "../modules/ingress"
  count  = local.public ? 1 : 0

  names               = module.names.names
  location            = var.platform.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = module.spoke.subnet_ids["appgw"]
  zones               = local.zones
  min_capacity        = local.is_prod ? 2 : 1
  backend = local.pattern == "iaas" ? {
    protocol = "Http", port = 80, fqdns = [], health_path = "/"
    } : {
    protocol = "Https", port = 443, fqdns = [module.paas[0].web_hostname], health_path = "/"
  }
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.platform.id
  tags                       = local.tags
}

# ---------- Compute: exactly one pattern ----------

module "iaas" {
  source = "../modules/pattern-iaas"
  count  = local.pattern == "iaas" ? 1 : 0

  app_name                    = var.app.name
  names                       = module.names.names
  location                    = var.platform.location
  resource_group_name         = azurerm_resource_group.this.name
  subnet_ids                  = module.spoke.subnet_ids
  size                        = var.app.compute_size
  instance_count              = var.app.instance_count
  zones                       = local.zones
  public_ingress              = local.public
  app_gateway_backend_pool_id = local.public ? module.ingress[0].backend_pool_id : null
  ssh_public_key              = var.ssh_public_key
  tags                        = local.tags
}

module "paas" {
  source = "../modules/pattern-paas"
  count  = local.pattern == "paas" ? 1 : 0

  names                          = module.names.names
  environment                    = var.app.environment
  location                       = var.platform.location
  resource_group_name            = azurerm_resource_group.this.name
  subnet_ids                     = module.spoke.subnet_ids
  size                           = var.app.compute_size
  instance_count                 = var.app.instance_count
  private_dns_zone_ids           = local.dns_zone_ids
  database_endpoint              = local.database_endpoint
  app_insights_connection_string = azurerm_application_insights.this.connection_string
  log_analytics_workspace_id     = data.azurerm_log_analytics_workspace.platform.id
  tags                           = local.tags
}

module "serverless" {
  source = "../modules/pattern-serverless"
  count  = local.pattern == "serverless" ? 1 : 0

  names                          = module.names.names
  environment                    = var.app.environment
  location                       = var.platform.location
  resource_group_name            = azurerm_resource_group.this.name
  subnet_ids                     = module.spoke.subnet_ids
  size                           = var.app.compute_size
  private_dns_zone_ids           = local.dns_zone_ids
  database_endpoint              = local.database_endpoint
  app_insights_connection_string = azurerm_application_insights.this.connection_string
  log_analytics_workspace_id     = data.azurerm_log_analytics_workspace.platform.id
  tags                           = local.tags
}
