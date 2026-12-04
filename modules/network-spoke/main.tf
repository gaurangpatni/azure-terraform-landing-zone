# Spoke VNet for one environment, peered to the hub in both directions.

locals {
  # Parse the hub VNet ID instead of asking for name and resource group separately.
  hub_id_parts            = split("/", var.hub_virtual_network_id)
  hub_resource_group_name = local.hub_id_parts[4]
  hub_virtual_network     = local.hub_id_parts[8]

  route_via_firewall = var.firewall_private_ip != null
  routed_subnets     = { for k, s in var.subnets : k => s if local.route_via_firewall && !s.private_endpoints }
}

resource "azurerm_virtual_network" "spoke" {
  name                = var.names["virtual_network"]
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = var.address_space
  tags                = var.tags
}

resource "azurerm_subnet" "this" {
  for_each = var.subnets

  name                 = "snet-${each.key}"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = [each.value.address_prefix]

  private_endpoint_network_policies = "Enabled"
}

# One NSG per subnet keeps rules small and easy to review.
resource "azurerm_network_security_group" "this" {
  for_each = var.subnets

  name                = "${var.names["network_security_group"]}-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  security_rule {
    name                       = "deny-internet-inbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = var.subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

# --- Peering (both directions are needed for traffic to flow) --------------

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                         = "peer-${azurerm_virtual_network.spoke.name}-to-hub"
  resource_group_name          = var.resource_group_name
  virtual_network_name         = azurerm_virtual_network.spoke.name
  remote_virtual_network_id    = var.hub_virtual_network_id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  use_remote_gateways          = false
}

resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                         = "peer-hub-to-${azurerm_virtual_network.spoke.name}"
  resource_group_name          = local.hub_resource_group_name
  virtual_network_name         = local.hub_virtual_network
  remote_virtual_network_id    = azurerm_virtual_network.spoke.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
}

# --- Private DNS links so private endpoints resolve inside the spoke -------

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = var.private_dns_zone_ids

  name                  = "link-${azurerm_virtual_network.spoke.name}"
  resource_group_name   = split("/", each.value)[4]
  private_dns_zone_name = each.key
  virtual_network_id    = azurerm_virtual_network.spoke.id
  registration_enabled  = false
  tags                  = var.tags
}

# --- Optional forced tunnelling through the hub firewall -------------------

resource "azurerm_route_table" "this" {
  count = local.route_via_firewall ? 1 : 0

  name                          = var.names["route_table"]
  resource_group_name           = var.resource_group_name
  location                      = var.location
  bgp_route_propagation_enabled = false
  tags                          = var.tags

  route {
    name                   = "default-via-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = var.firewall_private_ip
  }
}

resource "azurerm_subnet_route_table_association" "this" {
  for_each = local.routed_subnets

  subnet_id      = azurerm_subnet.this[each.key].id
  route_table_id = azurerm_route_table.this[0].id
}
