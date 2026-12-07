# Runs the whole app root against mocked providers with a real generated file:
#   tofu test -var-file=../config/generated/apps/<app>-<env>.tfvars.json
# CI runs it once for every generated app file, so every Excel row is checked
# by Terraform's own validation before anything reaches Azure.

mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
  mock_resource "azurerm_route_table" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/routeTables/rt" }
  }
  mock_resource "azurerm_monitor_action_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Insights/actionGroups/ag" }
  }
  mock_resource "azurerm_key_vault" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.KeyVault/vaults/kv", vault_uri = "https://kv.vault.azure.net/" }
  }
  mock_resource "azurerm_application_insights" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Insights/components/appi", connection_string = "InstrumentationKey=mock" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id", principal_id = "00000000-0000-0000-0000-0000000000aa", client_id = "00000000-0000-0000-0000-0000000000aa" }
  }
  mock_resource "azurerm_mssql_server" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Sql/servers/sql", fully_qualified_domain_name = "sql.database.windows.net" }
  }
  mock_resource "azurerm_mssql_database" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Sql/servers/sql/databases/appdb" }
  }
  mock_resource "azurerm_postgresql_flexible_server" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.DBforPostgreSQL/flexibleServers/psql", fqdn = "psql.postgres.database.azure.com" }
  }
  mock_resource "azurerm_cosmosdb_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.DocumentDB/databaseAccounts/cosmos", endpoint = "https://cosmos.documents.azure.com:443/" }
  }
  mock_resource "azurerm_lb" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/loadBalancers/lbi" }
  }
  mock_resource "azurerm_lb_backend_address_pool" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/loadBalancers/lbi/backendAddressPools/pool" }
  }
  mock_resource "azurerm_lb_probe" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/loadBalancers/lbi/probes/probe" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/publicIPAddresses/pip" }
  }
  mock_resource "azurerm_web_application_firewall_policy" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/applicationGatewayWebApplicationFirewallPolicies/waf" }
  }
  mock_resource "azurerm_application_gateway" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/applicationGateways/agw" }
  }
  mock_resource "azurerm_service_plan" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Web/serverFarms/asp" }
  }
  mock_resource "azurerm_linux_web_app" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Web/sites/app", default_hostname = "app.azurewebsites.net" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Storage/storageAccounts/st", primary_blob_endpoint = "https://st.blob.core.windows.net/" }
  }
  mock_resource "azurerm_function_app_flex_consumption" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Web/sites/func", default_hostname = "func.azurewebsites.net" }
  }
  mock_data "azurerm_client_config" {
    defaults = { tenant_id = "00000000-0000-0000-0000-0000000000ff", object_id = "00000000-0000-0000-0000-0000000000aa" }
  }
  mock_data "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub", address_space = ["10.0.0.0/22"] }
  }
  mock_data "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mgmt/providers/Microsoft.OperationalInsights/workspaces/log" }
  }
  mock_data "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/privateDnsZones/privatelink.example.net" }
  }
  mock_data "azurerm_firewall" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/azureFirewalls/afw", ip_configuration = [{ "name" : "primary", "private_ip_address" : "10.0.0.4", "public_ip_address_id" : "", "subnet_id" : "" }] }
  }
}

mock_provider "azurerm" {
  alias = "platform"
  mock_data "azurerm_client_config" {
    defaults = { tenant_id = "00000000-0000-0000-0000-0000000000ff", object_id = "00000000-0000-0000-0000-0000000000aa" }
  }
  mock_data "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub", address_space = ["10.0.0.0/22"] }
  }
  mock_data "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mgmt/providers/Microsoft.OperationalInsights/workspaces/log" }
  }
  mock_data "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/privateDnsZones/privatelink.example.net" }
  }
  mock_data "azurerm_firewall" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/azureFirewalls/afw", ip_configuration = [{ "name" : "primary", "private_ip_address" : "10.0.0.4", "public_ip_address_id" : "", "subnet_id" : "" }] }
  }
}

mock_provider "azapi" {}

# Microsoft's VNet module checks resource-ID formats, so its resources get
# well-formed fake IDs (one per subnet, so name-based checks pass too).
override_resource {
  target = module.spoke.module.vnet.azapi_resource.vnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app" }
}

override_resource {
  target = module.spoke.module.vnet.module.subnet["web"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/web" }
}

override_resource {
  target = module.spoke.module.vnet.module.subnet["app"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/app" }
}

override_resource {
  target = module.spoke.module.vnet.module.subnet["data"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/data" }
}

override_resource {
  target = module.spoke.module.vnet.module.subnet["appgw"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/appgw" }
}

override_resource {
  target = module.spoke.module.vnet.module.subnet["integration"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/integration" }
}

override_resource {
  target = module.spoke.module.vnet.module.subnet["functions"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/functions" }
}

variables {
  # Random bytes in public-key format (no private key exists) so IaaS rows plan.
  # The real key is a pipeline variable.
  ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFQjdPDnQivpDqPuqqcncz6CNYqEc+bXgoYyZi0VmL19 test-only-no-private-key"
}

run "row_plans_with_the_right_building_blocks" {
  command = plan

  assert {
    condition     = output.summary.compute_modules == 1
    error_message = "Exactly one compute pattern must be deployed."
  }

  assert {
    condition     = output.summary.database_modules == (var.app.database == "none" ? 0 : 1)
    error_message = "A database must exist only when the row asks for one."
  }

  assert {
    condition     = output.summary.ingress_modules == (var.app.public_ingress == "appgw-waf" ? 1 : 0)
    error_message = "Application Gateway must exist only for public apps."
  }

  assert {
    condition     = output.summary.team_role == (var.app.environment == "prod" ? "Reader" : "Contributor")
    error_message = "The app team must be read-only in prod."
  }

  assert {
    condition     = alltrue([for s in keys(var.network.subnets) : contains(output.summary.nsg_rules, "${s}/deny-vnet-inbound")])
    error_message = "Every subnet must have a security group ending in a deny rule."
  }

  assert {
    condition     = azurerm_key_vault.this.public_network_access_enabled == false && azurerm_key_vault.this.purge_protection_enabled
    error_message = "Key Vault must be private with purge protection."
  }

  assert {
    condition     = length(output.summary.zones) == (var.app.environment == "prod" ? 3 : 0)
    error_message = "prod must spread over three availability zones."
  }
}

run "production_profile_routes_through_the_hub_firewall" {
  command = plan

  variables {
    platform = {
      org_prefix         = "cnt"
      location           = "eastus2"
      cost_profile       = "production"
      subscription_id    = "00000000-0000-0000-0000-000000000001"
      log_retention_days = 30
    }
  }

  assert {
    condition     = output.summary.routed_to_firewall && length(module.spoke.nsg_rule_keys) > 0
    error_message = "On the production profile every spoke must route through the hub firewall."
  }
}
