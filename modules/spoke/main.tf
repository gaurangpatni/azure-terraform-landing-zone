# One app's network: VNet + subnets (AVM), a network security group per subnet,
# a route to the hub firewall, peering with the hub, and links to the hub's
# private DNS zones.
#
# Security rules are owned by the platform team and live here as a nested map
# (subnet role => rule name => rule). Architects choose a pattern in Excel;
# they do not write firewall rules.

locals {
  has = { for k in keys(var.subnets) : k => true }

  # Who may reach the web tier: the Application Gateway when the app is public,
  # otherwise only the hub (internal users through VPN/ExpressRoute).
  web_sources = var.public_ingress ? ["subnet:appgw"] : ["hub"]

  rule_sets = {
    appgw = {
      gateway-manager = { priority = 100, sources = ["GatewayManager"], ports = ["65200-65535"], protocol = "Tcp" }
      load-balancer   = { priority = 110, sources = ["AzureLoadBalancer"], ports = ["*"], protocol = "*" }
      internet-web    = { priority = 120, sources = ["Internet"], ports = ["80", "443"], protocol = "Tcp" }
    }
    web = {
      clients       = { priority = 100, sources = local.web_sources, ports = ["80"], protocol = "Tcp" }
      load-balancer = { priority = 110, sources = ["AzureLoadBalancer"], ports = ["*"], protocol = "*" }
      ssh-from-hub  = { priority = 120, sources = ["hub"], ports = ["22"], protocol = "Tcp" }
    }
    app = {
      from-web      = { priority = 100, sources = ["subnet:web"], ports = ["8080"], protocol = "Tcp" }
      load-balancer = { priority = 110, sources = ["AzureLoadBalancer"], ports = ["*"], protocol = "*" }
      ssh-from-hub  = { priority = 120, sources = ["hub"], ports = ["22"], protocol = "Tcp" }
    }
    data = {
      from-spoke = { priority = 100, sources = ["spoke"], ports = ["443", "1433", "5432"], protocol = "Tcp" }
      from-hub   = { priority = 110, sources = ["hub"], ports = ["443"], protocol = "Tcp" }
    }
    # VNet integration subnets only send traffic out; nothing comes in.
    integration = {}
    functions   = {}
  }

  # Every subnet ends with an explicit deny, because Azure's default rules
  # allow all traffic from any peered network.
  deny_rule = {
    deny-vnet-inbound = { priority = 4000, sources = ["VirtualNetwork"], ports = ["*"], protocol = "*", access = "Deny" }
  }

  resolve = {
    hub   = var.hub_address_space
    spoke = var.address_space
  }

  # Flatten to "<subnet>/<rule>" => rule with real address prefixes.
  nsg_rules = merge([
    for subnet, _ in var.subnets : {
      for name, rule in merge(local.rule_sets[subnet], local.deny_rule) :
      "${subnet}/${name}" => {
        subnet   = subnet
        name     = name
        priority = rule.priority
        access   = try(rule.access, "Allow")
        protocol = rule.protocol
        ports    = rule.ports
        sources = [
          for s in rule.sources :
          startswith(s, "subnet:") ? var.subnets[trimprefix(s, "subnet:")].address_prefix : lookup(local.resolve, s, s)
        ]
      }
      # Skip a rule that points at a subnet this pattern does not have.
      if alltrue([for s in rule.sources : !startswith(s, "subnet:") || lookup(local.has, trimprefix(s, "subnet:"), false)])
    }
  ]...)

  use_firewall = var.firewall_private_ip != null
}

resource "azurerm_network_security_group" "this" {
  for_each = var.subnets

  name                = "${var.names.nsg_prefix}-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_network_security_rule" "this" {
  for_each = local.nsg_rules

  name                        = each.value.name
  priority                    = each.value.priority
  direction                   = "Inbound"
  access                      = each.value.access
  protocol                    = each.value.protocol
  source_port_range           = "*"
  source_address_prefixes     = length(each.value.sources) > 1 ? each.value.sources : null
  source_address_prefix       = length(each.value.sources) == 1 ? each.value.sources[0] : null
  destination_address_prefix  = var.subnets[each.value.subnet].address_prefix
  destination_port_ranges     = length(each.value.ports) > 1 ? each.value.ports : null
  destination_port_range      = length(each.value.ports) == 1 ? each.value.ports[0] : null
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.this[each.value.subnet].name
}

resource "azurerm_monitor_diagnostic_setting" "nsg" {
  for_each = var.subnets

  name                           = "to-log-analytics"
  target_resource_id             = azurerm_network_security_group.this[each.key].id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }
}

# All outbound traffic goes through the hub firewall (production profile).
resource "azurerm_route_table" "this" {
  count = local.use_firewall ? 1 : 0

  name                          = var.names.route_table
  location                      = var.location
  resource_group_name           = var.resource_group_name
  bgp_route_propagation_enabled = false
  tags                          = var.tags

  route {
    name                   = "default-to-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = var.firewall_private_ip
  }
}

module "vnet" {
  # Microsoft's verified VNet module, v0.23.0, pinned to the tag's commit so the
  # code cannot change under us (supply-chain safety; Checkov CKV_TF_1).
  source = "git::https://github.com/Azure/terraform-azurerm-avm-res-network-virtualnetwork.git?ref=874b2d1ce38cd59ca0759d416cb3e174c2543ffb"

  name             = var.names.virtual_network
  location         = var.location
  parent_id        = var.resource_group_id
  address_space    = [var.address_space]
  enable_telemetry = false
  tags             = var.tags

  subnets = {
    for key, s in var.subnets : key => {
      name                              = "snet-${key}"
      address_prefix                    = s.address_prefix
      network_security_group            = { id = azurerm_network_security_group.this[key].id }
      route_table                       = local.use_firewall && s.route_to_firewall ? { id = azurerm_route_table.this[0].id } : null
      private_endpoint_network_policies = "Enabled"
      delegations = s.delegation == null ? [] : [{
        name               = "delegation"
        service_delegation = { name = s.delegation }
      }]
    }
  }

  peerings = {
    hub = {
      name                               = "peer-to-hub"
      remote_virtual_network_resource_id = var.hub_virtual_network_id
      allow_forwarded_traffic            = true
      create_reverse_peering             = true
      reverse_name                       = "peer-${var.names.virtual_network}"
      reverse_allow_forwarded_traffic    = true
    }
  }

  diagnostic_settings = {
    law = { workspace_resource_id = var.log_analytics_workspace_id }
  }

  depends_on = [azurerm_network_security_rule.this]
}

# Private DNS zones live in the hub subscription, so the links are created
# with the platform provider.
resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = var.private_dns_zone_ids
  provider = azurerm.platform

  name                  = "link-${var.names.virtual_network}"
  resource_group_name   = split("/", each.value)[4]
  private_dns_zone_name = split("/", each.value)[8]
  virtual_network_id    = module.vnet.resource_id
  registration_enabled  = false
  tags                  = var.tags
}
