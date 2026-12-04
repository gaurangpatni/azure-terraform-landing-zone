# Platform landing zone: shared connectivity (hub), management (logs),
# governance (policy, budget) and the platform Key Vault.
# Apply this root first; dev and prod look up the hub by name.

data "azurerm_subscription" "current" {}

module "naming" {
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
  names = module.naming.names
  tags  = module.naming.tags

  # Hub address plan (10.0.0.0/22):
  #   10.0.0.0/26   AzureFirewallSubnet (only when enable_firewall)
  #   10.0.0.64/26  AzureBastionSubnet  (only when enable_bastion)
  #   10.0.1.0/24   snet-shared-services (private endpoints)
  hub_address_space = ["10.0.0.0/22"]
}

resource "azurerm_resource_group" "connectivity" {
  name     = "${local.names.resource_group_prefix}-connectivity"
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "management" {
  name     = "${local.names.resource_group_prefix}-management"
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "security" {
  name     = "${local.names.resource_group_prefix}-security"
  location = var.location
  tags     = local.tags
}

module "log_analytics" {
  source = "../../modules/log-analytics"

  name                = local.names.log_analytics
  resource_group_name = azurerm_resource_group.management.name
  location            = var.location
  retention_in_days   = 30
  export_activity_log = true
  subscription_id     = data.azurerm_subscription.current.id
  tags                = local.tags
}

module "hub" {
  source = "../../modules/network-hub"

  names                         = local.names
  resource_group_name           = azurerm_resource_group.connectivity.name
  location                      = var.location
  address_space                 = local.hub_address_space
  shared_services_subnet_prefix = "10.0.1.0/24"

  enable_firewall            = var.enable_firewall
  firewall_subnet_prefix     = "10.0.0.0/26"
  enable_bastion             = var.enable_bastion
  bastion_subnet_prefix      = "10.0.0.64/26"
  log_analytics_workspace_id = module.log_analytics.id

  private_dns_zones = ["privatelink.vaultcore.azure.net"]
  tags              = local.tags
}

module "key_vault" {
  source = "../../modules/key-vault"

  name                       = local.names.key_vault
  resource_group_name        = azurerm_resource_group.security.name
  location                   = var.location
  soft_delete_retention_days = 90
  log_analytics_workspace_id = module.log_analytics.id

  private_endpoint = {
    name                = "${local.names.private_endpoint}-kv"
    subnet_id           = module.hub.shared_services_subnet_id
    private_dns_zone_id = module.hub.private_dns_zone_ids["privatelink.vaultcore.azure.net"]
  }

  tags = local.tags
}

module "policy" {
  source = "../../modules/policy"

  subscription_id   = data.azurerm_subscription.current.id
  name_prefix       = local.names.policy_assignment
  allowed_locations = var.allowed_locations
  required_tags     = module.naming.mandatory_tag_keys
  enforce           = var.policy_enforce
}

module "budget" {
  source = "../../modules/budget"

  name            = local.names.budget
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.budget_amount
  contact_emails  = var.budget_contact_emails
}
