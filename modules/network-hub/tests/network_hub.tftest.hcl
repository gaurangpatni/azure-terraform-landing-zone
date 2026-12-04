# Unit tests with a mocked azurerm provider: no Azure login needed.

mock_provider "azurerm" {
  mock_resource "azurerm_virtual_network" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test"
    }
  }

  mock_resource "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/snet-test"
    }
  }

  mock_resource "azurerm_network_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/networkSecurityGroups/nsg-test"
    }
  }

  mock_resource "azurerm_public_ip" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/publicIPAddresses/pip-test"
    }
  }

  mock_resource "azurerm_firewall_policy" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/firewallPolicies/afwp-test"
    }
  }

  mock_resource "azurerm_firewall" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/azureFirewalls/afw-test"
    }
  }
}

variables {
  resource_group_name           = "rg-lz-platform-eus2-connectivity"
  location                      = "eastus2"
  address_space                 = ["10.0.0.0/22"]
  shared_services_subnet_prefix = "10.0.1.0/24"
  names = {
    virtual_network        = "vnet-lz-platform-eus2-001"
    network_security_group = "nsg-lz-platform-eus2"
    firewall               = "afw-lz-platform-eus2-001"
    firewall_policy        = "afwp-lz-platform-eus2-001"
    bastion                = "bas-lz-platform-eus2-001"
    public_ip              = "pip-lz-platform-eus2"
  }
  tags = {
    environment = "platform"
  }
}

run "cost_gated_features_off_by_default" {
  command = plan

  assert {
    condition     = length(azurerm_firewall.this) == 0 && length(azurerm_public_ip.firewall) == 0
    error_message = "Azure Firewall must not be created unless enable_firewall is true."
  }

  assert {
    condition     = length(azurerm_bastion_host.this) == 0 && length(azurerm_public_ip.bastion) == 0
    error_message = "Azure Bastion must not be created unless enable_bastion is true."
  }

  assert {
    condition     = output.firewall_private_ip == null
    error_message = "firewall_private_ip should be null when the firewall is off."
  }
}

run "shared_subnet_has_nsg" {
  command = plan

  assert {
    condition     = azurerm_subnet.shared.address_prefixes[0] == "10.0.1.0/24"
    error_message = "Shared services subnet prefix not applied."
  }

  assert {
    condition     = azurerm_network_security_group.shared.name == "nsg-lz-platform-eus2-shared-services"
    error_message = "NSG name does not follow the convention."
  }
}

run "key_vault_dns_zone_linked_to_hub" {
  command = plan

  assert {
    condition     = contains(keys(azurerm_private_dns_zone.this), "privatelink.vaultcore.azure.net")
    error_message = "Key Vault private DNS zone missing."
  }

  assert {
    condition     = length(azurerm_private_dns_zone_virtual_network_link.hub) == length(var.private_dns_zones)
    error_message = "Every private DNS zone must be linked to the hub VNet."
  }
}

run "firewall_and_bastion_when_enabled" {
  command = plan

  variables {
    enable_firewall        = true
    firewall_subnet_prefix = "10.0.0.0/26"
    enable_bastion         = true
    bastion_subnet_prefix  = "10.0.0.64/26"

    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
  }

  # The provider checks the subnet name inside the ID, so the mocks need
  # IDs that end in the names Azure requires.
  override_resource {
    target = azurerm_subnet.firewall
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/AzureFirewallSubnet"
    }
  }

  override_resource {
    target = azurerm_subnet.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/AzureBastionSubnet"
    }
  }

  assert {
    condition     = azurerm_subnet.firewall[0].name == "AzureFirewallSubnet"
    error_message = "Firewall subnet must use the name Azure requires."
  }

  assert {
    condition     = azurerm_firewall_policy.this[0].threat_intelligence_mode == "Deny"
    error_message = "Firewall policy must block known-malicious traffic."
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.firewall) == 1
    error_message = "Firewall logs must be sent to Log Analytics."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.bastion) == 1
    error_message = "AzureBastionSubnet must have its NSG."
  }

  assert {
    condition     = azurerm_bastion_host.this[0].name == "bas-lz-platform-eus2-001"
    error_message = "Bastion name does not follow the convention."
  }
}

run "firewall_needs_subnet_prefix" {
  command = plan

  variables {
    enable_firewall            = true
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
  }

  expect_failures = [azurerm_virtual_network.hub]
}

run "firewall_needs_log_workspace" {
  command = plan

  variables {
    enable_firewall        = true
    firewall_subnet_prefix = "10.0.0.0/26"
  }

  expect_failures = [azurerm_virtual_network.hub]
}

run "rejects_invalid_cidr" {
  command = plan

  variables {
    address_space = ["10.0.0.300/22"]
  }

  expect_failures = [var.address_space]
}

run "rejects_small_firewall_subnet" {
  command = plan

  variables {
    enable_firewall        = true
    firewall_subnet_prefix = "10.0.0.0/28"
  }

  expect_failures = [var.firewall_subnet_prefix]
}
