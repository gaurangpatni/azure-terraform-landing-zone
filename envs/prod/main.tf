# Prod application landing zone: one spoke VNet peered to the platform hub,
# and a Key Vault for this environment's secrets, reachable only privately.
# dev and prod use the same modules; only sizes and address ranges differ.

data "azurerm_subscription" "current" {}

module "naming" {
  source = "../../modules/naming"

  workload            = var.workload
  environment         = "prod"
  location            = var.location
  unique_seed         = data.azurerm_subscription.current.subscription_id
  owner               = var.owner
  cost_centre         = var.cost_centre
  data_classification = var.data_classification
}

# Same convention, platform environment: gives the names of the shared
# resources so this root can look them up without hard-coding them.
module "platform_naming" {
  source = "../../modules/naming"

  workload            = var.workload
  environment         = "platform"
  location            = var.location
  unique_seed         = data.azurerm_subscription.current.subscription_id
  owner               = var.owner
  cost_centre         = var.cost_centre
  data_classification = var.data_classification
}

locals {
  names          = module.naming.names
  tags           = module.naming.tags
  platform_names = module.platform_naming.names

  # Spoke address plan (10.20.0.0/20, room for scale-out):
  #   10.20.0.0/22   snet-app
  #   10.20.4.0/23   snet-data
  #   10.20.6.0/26   snet-private-endpoints
  #   10.20.8.0/21   free for growth
  spoke_address_space = ["10.20.0.0/20"]
}

# --- Shared platform resources (created by envs/platform) -----------------

data "azurerm_virtual_network" "hub" {
  name                = local.platform_names.virtual_network
  resource_group_name = "${local.platform_names.resource_group_prefix}-connectivity"
}

data "azurerm_private_dns_zone" "key_vault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = "${local.platform_names.resource_group_prefix}-connectivity"
}

data "azurerm_log_analytics_workspace" "platform" {
  name                = local.platform_names.log_analytics
  resource_group_name = "${local.platform_names.resource_group_prefix}-management"
}

# --- This environment -------------------------------------------------------

resource "azurerm_resource_group" "network" {
  name     = "${local.names.resource_group_prefix}-network"
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "security" {
  name     = "${local.names.resource_group_prefix}-security"
  location = var.location
  tags     = local.tags
}

module "spoke" {
  source = "../../modules/network-spoke"

  names                  = local.names
  resource_group_name    = azurerm_resource_group.network.name
  location               = var.location
  address_space          = local.spoke_address_space
  hub_virtual_network_id = data.azurerm_virtual_network.hub.id
  firewall_private_ip    = var.hub_firewall_private_ip

  subnets = {
    app = {
      address_prefix = "10.20.0.0/22"
    }
    data = {
      address_prefix = "10.20.4.0/23"
    }
    private-endpoints = {
      address_prefix    = "10.20.6.0/26"
      private_endpoints = true
    }
  }

  private_dns_zone_ids = {
    (data.azurerm_private_dns_zone.key_vault.name) = data.azurerm_private_dns_zone.key_vault.id
  }

  tags = local.tags
}

module "key_vault" {
  source = "../../modules/key-vault"

  name                = local.names.key_vault
  resource_group_name = azurerm_resource_group.security.name
  location            = var.location

  # Maximum recovery window in prod.
  soft_delete_retention_days = 90

  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.platform.id

  private_endpoint = {
    name                = "${local.names.private_endpoint}-kv"
    subnet_id           = module.spoke.private_endpoint_subnet_id
    private_dns_zone_id = data.azurerm_private_dns_zone.key_vault.id
  }

  tags = local.tags
}
