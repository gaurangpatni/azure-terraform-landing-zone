# Runs the whole platform root against mocked providers, using the real
# generated input file:
#   tofu test -var-file=../config/generated/platform.tfvars.json
# (terraform test takes the same flag.)

mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock" }
  }
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.OperationalInsights/workspaces/log" }
  }
  mock_resource "azurerm_monitor_action_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Insights/actionGroups/ag" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/publicIPAddresses/pip" }
  }
  mock_resource "azurerm_firewall_policy" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/firewallPolicies/afwp" }
  }
  mock_resource "azurerm_firewall" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/azureFirewalls/afw" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
}

mock_provider "azapi" {}

# Microsoft's VNet module checks resource-ID formats, so its resources get
# well-formed fake IDs (one per subnet, so name-based checks pass too).
override_resource {
  target = module.hub.module.vnet.azapi_resource.vnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-hub" }
}

override_resource {
  target = module.hub.module.vnet.module.subnet["AzureFirewallSubnet"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/AzureFirewallSubnet" }
}

override_resource {
  target = module.hub.module.vnet.module.subnet["AzureBastionSubnet"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/AzureBastionSubnet" }
}

override_resource {
  target = module.hub.module.vnet.module.subnet["GatewaySubnet"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/GatewaySubnet" }
}

override_resource {
  target = module.hub.module.vnet.module.subnet["snet-shared-pe"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mock/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/snet-shared-pe" }
}

run "generated_config_plans_cleanly" {
  command = plan

  assert {
    condition     = azurerm_resource_group.hub.name == "rg-${var.org_prefix}-hub-platform-${module.hub_names.region_code}"
    error_message = "Hub resource group must follow the naming convention."
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.activity_log) == length(toset(concat([var.platform_subscription_id], var.app_subscription_ids)))
    error_message = "Activity logs must be collected from every subscription."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.local_authentication_enabled == false
    error_message = "Log Analytics must accept Entra ID sign-in only."
  }

  assert {
    condition     = var.cost_profile == "production" || !output.hub_services.firewall && !output.hub_services.bastion
    error_message = "The trial profile must leave out the firewall and Bastion."
  }
}

run "production_profile_turns_on_firewall_and_bastion" {
  command = plan

  variables {
    cost_profile = "production"
  }

  assert {
    condition     = output.hub_services.firewall && output.hub_services.bastion
    error_message = "The production profile must include the firewall and Bastion."
  }
}
