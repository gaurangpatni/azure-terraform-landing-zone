# Plan tests with mocked providers: no Azure connection needed.

mock_provider "azurerm" {
  mock_resource "azurerm_public_ip" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/publicIPAddresses/pip" }
  }
  mock_resource "azurerm_firewall_policy" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/firewallPolicies/afwp" }
  }
  mock_resource "azurerm_firewall" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/azureFirewalls/afw" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
}
mock_provider "azapi" {}

# Microsoft's VNet module checks resource-ID formats, so its resources get
# well-formed fake IDs (one per subnet, so name-based checks pass too).
override_resource {
  target = module.vnet.azapi_resource.vnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub" }
}

override_resource {
  target = module.vnet.module.subnet["AzureFirewallSubnet"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/AzureFirewallSubnet" }
}

override_resource {
  target = module.vnet.module.subnet["AzureBastionSubnet"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/AzureBastionSubnet" }
}

override_resource {
  target = module.vnet.module.subnet["GatewaySubnet"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/GatewaySubnet" }
}

override_resource {
  target = module.vnet.module.subnet["snet-shared-pe"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/snet-shared-pe" }
}

variables {
  names = {
    virtual_network  = "vnet-cnt-hub-platform-eus2"
    nsg_prefix       = "nsg-cnt-hub-platform-eus2"
    public_ip_prefix = "pip-cnt-hub-platform-eus2"
    firewall         = "afw-cnt-hub-platform-eus2"
    firewall_policy  = "afwp-cnt-hub-platform-eus2"
    bastion          = "bas-cnt-hub-platform-eus2"
  }
  location            = "eastus2"
  resource_group_id   = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub"
  resource_group_name = "rg-hub"
  address_space       = "10.0.0.0/22"
  subnets = {
    AzureFirewallSubnet = "10.0.0.0/26"
    AzureBastionSubnet  = "10.0.0.64/26"
    GatewaySubnet       = "10.0.0.128/27"
    snet-shared-pe      = "10.0.0.160/27"
  }
  spoke_address_pool = "10.64.0.0/12"
  private_dns_zones = {
    keyvault = "privatelink.vaultcore.azure.net"
    blob     = "privatelink.blob.core.windows.net"
  }
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mgmt/providers/Microsoft.OperationalInsights/workspaces/log"
  tags                       = { owner = "platform-team@example.com" }
}

run "trial_profile_has_no_firewall_or_bastion" {
  command = plan

  variables {
    firewall_enabled = false
    bastion_enabled  = false
  }

  assert {
    condition     = length(azurerm_firewall.this) == 0 && length(azurerm_bastion_host.this) == 0
    error_message = "The trial profile must not create the expensive hub services."
  }

  assert {
    condition     = length(azurerm_private_dns_zone.this) == 2 && length(azurerm_private_dns_zone_virtual_network_link.hub) == 2
    error_message = "Each private DNS zone must be created and linked to the hub."
  }
}

run "production_profile_adds_firewall_and_bastion" {
  command = plan

  variables {
    firewall_enabled = true
    bastion_enabled  = true
    zones            = ["1", "2", "3"]
  }

  assert {
    condition     = azurerm_firewall_policy.this[0].threat_intelligence_mode == "Deny" && azurerm_firewall.this[0].sku_tier == "Standard"
    error_message = "Firewall must be Standard with threat intelligence in Deny mode."
  }

  assert {
    condition     = length(azurerm_bastion_host.this) == 1 && azurerm_firewall.this[0].zones != null
    error_message = "Production must have Bastion and a zone-redundant firewall."
  }
}

run "missing_required_subnet_is_rejected" {
  command = plan

  variables {
    firewall_enabled = false
    bastion_enabled  = false
    subnets          = { GatewaySubnet = "10.0.0.128/27" }
  }

  expect_failures = [var.subnets]
}
