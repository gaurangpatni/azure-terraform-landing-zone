# Plan tests with mocked providers, using the subnet layouts the converter
# produces for an IaaS app and a serverless app.

mock_provider "azurerm" {
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
  mock_resource "azurerm_route_table" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/routeTables/rt" }
  }
}

mock_provider "azurerm" {
  alias = "platform"
}

mock_provider "azapi" {}

# Microsoft's VNet module checks resource-ID formats, so its resources get
# well-formed fake IDs (one per subnet, so name-based checks pass too).
override_resource {
  target = module.vnet.azapi_resource.vnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app" }
}

override_resource {
  target = module.vnet.module.subnet["web"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/web" }
}

override_resource {
  target = module.vnet.module.subnet["app"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/app" }
}

override_resource {
  target = module.vnet.module.subnet["data"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/data" }
}

override_resource {
  target = module.vnet.module.subnet["appgw"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/appgw" }
}

override_resource {
  target = module.vnet.module.subnet["integration"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/integration" }
}

override_resource {
  target = module.vnet.module.subnet["functions"].azapi_resource.subnet
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app/providers/Microsoft.Network/virtualNetworks/vnet-app/subnets/functions" }
}

variables {
  names = {
    virtual_network = "vnet-cnt-shop-prod-eus2"
    nsg_prefix      = "nsg-cnt-shop-prod-eus2"
    route_table     = "rt-cnt-shop-prod-eus2"
  }
  location               = "eastus2"
  resource_group_id      = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-app"
  resource_group_name    = "rg-app"
  address_space          = "10.64.3.0/24"
  hub_virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub"
  hub_address_space      = "10.0.0.0/22"
  public_ingress         = true
  subnets = {
    web   = { address_prefix = "10.64.3.0/26", route_to_firewall = true }
    app   = { address_prefix = "10.64.3.64/26", route_to_firewall = true }
    data  = { address_prefix = "10.64.3.128/27", route_to_firewall = true }
    appgw = { address_prefix = "10.64.3.192/26", route_to_firewall = false }
  }
  private_dns_zone_ids = {
    keyvault = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-hub/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  }
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-mgmt/providers/Microsoft.OperationalInsights/workspaces/log"
  tags                       = { owner = "shop-team@example.com" }
}

run "iaas_tiers_only_talk_in_order" {
  command = plan

  assert {
    condition     = azurerm_network_security_rule.this["web/clients"].source_address_prefix == "10.64.3.192/26"
    error_message = "A public web tier must accept traffic only from the Application Gateway subnet."
  }

  assert {
    condition     = azurerm_network_security_rule.this["app/from-web"].source_address_prefix == "10.64.3.0/26" && azurerm_network_security_rule.this["app/from-web"].destination_port_range == "8080"
    error_message = "The app tier must accept only the web tier on 8080."
  }

  assert {
    condition     = alltrue([for s in keys(var.subnets) : azurerm_network_security_rule.this["${s}/deny-vnet-inbound"].access == "Deny"])
    error_message = "Every subnet must end with an explicit deny of other VNet traffic."
  }

  assert {
    condition     = length(azurerm_route_table.this) == 0
    error_message = "Without a firewall (trial profile) there must be no route table."
  }

  assert {
    condition     = azurerm_private_dns_zone_virtual_network_link.this["keyvault"].resource_group_name == "rg-hub" && azurerm_private_dns_zone_virtual_network_link.this["keyvault"].private_dns_zone_name == "privatelink.vaultcore.azure.net"
    error_message = "DNS link must target the hub zone parsed from its ID."
  }
}

run "internal_app_takes_clients_from_the_hub_only" {
  command = plan

  variables {
    public_ingress = false
  }

  assert {
    condition     = azurerm_network_security_rule.this["web/clients"].source_address_prefix == "10.0.0.0/22"
    error_message = "An internal web tier must accept clients from the hub only."
  }
}

run "production_routes_through_the_firewall" {
  command = plan

  variables {
    firewall_private_ip = "10.0.0.4"
  }

  assert {
    condition     = one(azurerm_route_table.this[0].route).next_hop_in_ip_address == "10.0.0.4" && azurerm_route_table.this[0].bgp_route_propagation_enabled == false
    error_message = "Default route must point at the firewall with BGP propagation off."
  }
}

run "serverless_layout_has_no_inbound_rules_on_the_functions_subnet" {
  command = plan

  variables {
    public_ingress = false
    subnets = {
      functions = { address_prefix = "10.64.2.0/26", delegation = "Microsoft.App/environments", route_to_firewall = true }
      data      = { address_prefix = "10.64.2.64/27", route_to_firewall = true }
    }
  }

  assert {
    condition     = output.nsg_rule_keys == tolist(["data/deny-vnet-inbound", "data/from-hub", "data/from-spoke", "functions/deny-vnet-inbound"])
    error_message = "Functions subnet must have only the deny rule; data subnet allows the spoke and hub."
  }
}
