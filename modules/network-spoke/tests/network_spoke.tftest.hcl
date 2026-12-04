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

  mock_resource "azurerm_route_table" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/routeTables/rt-test"
    }
  }
}

variables {
  resource_group_name    = "rg-lz-dev-eus2-network"
  location               = "eastus2"
  address_space          = ["10.10.0.0/22"]
  hub_virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-lz-platform-eus2-connectivity/providers/Microsoft.Network/virtualNetworks/vnet-lz-platform-eus2-001"
  subnets = {
    app = {
      address_prefix = "10.10.0.0/24"
    }
    data = {
      address_prefix = "10.10.1.0/24"
    }
    private-endpoints = {
      address_prefix    = "10.10.2.0/26"
      private_endpoints = true
    }
  }
  private_dns_zone_ids = {
    "privatelink.vaultcore.azure.net" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-lz-platform-eus2-connectivity/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  }
  names = {
    virtual_network        = "vnet-lz-dev-eus2-001"
    network_security_group = "nsg-lz-dev-eus2"
    route_table            = "rt-lz-dev-eus2-001"
  }
  tags = {
    environment = "dev"
  }
}

run "peering_in_both_directions" {
  command = plan

  assert {
    condition     = azurerm_virtual_network_peering.hub_to_spoke.resource_group_name == "rg-lz-platform-eus2-connectivity"
    error_message = "Hub-side peering must be created in the hub resource group parsed from the hub ID."
  }

  assert {
    condition     = azurerm_virtual_network_peering.hub_to_spoke.virtual_network_name == "vnet-lz-platform-eus2-001"
    error_message = "Hub-side peering must be attached to the hub VNet."
  }

  assert {
    condition     = azurerm_virtual_network_peering.spoke_to_hub.remote_virtual_network_id == var.hub_virtual_network_id
    error_message = "Spoke-side peering must point at the hub."
  }
}

run "every_subnet_has_its_own_nsg" {
  command = plan

  assert {
    condition     = length(azurerm_subnet.this) == 3
    error_message = "Expected three subnets."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == length(azurerm_subnet.this)
    error_message = "Every subnet must be associated with an NSG."
  }

  assert {
    condition     = azurerm_network_security_group.this["app"].name == "nsg-lz-dev-eus2-app"
    error_message = "NSG name does not follow the convention."
  }
}

run "dns_zone_linked_to_spoke" {
  command = plan

  assert {
    condition     = azurerm_private_dns_zone_virtual_network_link.this["privatelink.vaultcore.azure.net"].resource_group_name == "rg-lz-platform-eus2-connectivity"
    error_message = "DNS link must be created next to the zone in the hub resource group."
  }
}

run "no_route_table_without_firewall" {
  command = plan

  assert {
    condition     = length(azurerm_route_table.this) == 0 && length(azurerm_subnet_route_table_association.this) == 0
    error_message = "No route table expected when firewall_private_ip is null."
  }
}

run "default_route_via_firewall" {
  command = plan

  variables {
    firewall_private_ip = "10.0.0.4"
  }

  assert {
    condition     = one(azurerm_route_table.this[0].route).next_hop_in_ip_address == "10.0.0.4"
    error_message = "Default route must point at the firewall."
  }

  assert {
    condition     = length(azurerm_subnet_route_table_association.this) == 2
    error_message = "App and data subnets are routed; the private endpoint subnet is not."
  }
}

run "rejects_bad_hub_id" {
  command = plan

  variables {
    hub_virtual_network_id = "vnet-lz-platform-eus2-001"
  }

  expect_failures = [var.hub_virtual_network_id]
}

run "rejects_invalid_subnet_prefix" {
  command = plan

  variables {
    subnets = {
      app = {
        address_prefix = "10.10.0.0/33"
      }
    }
  }

  expect_failures = [var.subnets]
}
