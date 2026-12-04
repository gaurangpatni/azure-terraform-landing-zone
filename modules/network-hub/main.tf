# Hub VNet: the single place for shared network services.
# Spokes peer to it; spokes never peer to each other.

resource "azurerm_virtual_network" "hub" {
  name                = var.names["virtual_network"]
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = var.address_space
  tags                = var.tags

  lifecycle {
    precondition {
      condition     = !var.enable_firewall || var.firewall_subnet_prefix != null
      error_message = "firewall_subnet_prefix is required when enable_firewall is true."
    }

    precondition {
      condition     = !var.enable_firewall || var.log_analytics_workspace_id != null
      error_message = "log_analytics_workspace_id is required when enable_firewall is true, so firewall logs are kept."
    }

    precondition {
      condition     = !var.enable_bastion || var.bastion_subnet_prefix != null
      error_message = "bastion_subnet_prefix is required when enable_bastion is true."
    }
  }
}

# --- Shared services subnet (private endpoints) ---------------------------

resource "azurerm_subnet" "shared" {
  name                 = "snet-shared-services"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.shared_services_subnet_prefix]

  # Lets NSG rules apply to private endpoint traffic as well.
  private_endpoint_network_policies = "Enabled"
}

resource "azurerm_network_security_group" "shared" {
  name                = "${var.names["network_security_group"]}-shared-services"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  # Azure's default rules already block Internet inbound. This explicit rule
  # makes the intent visible in code review and in the portal.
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

resource "azurerm_subnet_network_security_group_association" "shared" {
  subnet_id                 = azurerm_subnet.shared.id
  network_security_group_id = azurerm_network_security_group.shared.id
}

# --- Private DNS zones for private endpoints -------------------------------

resource "azurerm_private_dns_zone" "this" {
  for_each = var.private_dns_zones

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "hub" {
  for_each = var.private_dns_zones

  name                  = "link-${azurerm_virtual_network.hub.name}"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.this[each.key].name
  virtual_network_id    = azurerm_virtual_network.hub.id
  registration_enabled  = false
  tags                  = var.tags
}

# --- Optional: Azure Firewall (cost-gated) ---------------------------------

resource "azurerm_subnet" "firewall" {
  count = var.enable_firewall ? 1 : 0

  name                 = "AzureFirewallSubnet" # name required by Azure
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.firewall_subnet_prefix]
}

resource "azurerm_public_ip" "firewall" {
  count = var.enable_firewall ? 1 : 0

  name                = "${var.names["public_ip"]}-firewall"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags
}

resource "azurerm_firewall_policy" "this" {
  count = var.enable_firewall ? 1 : 0

  name                     = var.names["firewall_policy"]
  resource_group_name      = var.resource_group_name
  location                 = var.location
  sku                      = "Standard"
  threat_intelligence_mode = "Deny"
  tags                     = var.tags
}

resource "azurerm_firewall" "this" {
  count = var.enable_firewall ? 1 : 0

  #checkov:skip=CKV_AZURE_216:Threat intelligence is set to Deny on the attached firewall policy, which is where Azure applies it when a policy is used.
  name                = var.names["firewall"]
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.this[0].id
  zones               = ["1", "2", "3"]
  tags                = var.tags

  ip_configuration {
    name                 = "ipconfig"
    subnet_id            = azurerm_subnet.firewall[0].id
    public_ip_address_id = azurerm_public_ip.firewall[0].id
  }
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  # Count only depends on the flag: the workspace ID is often unknown until apply.
  count = var.enable_firewall ? 1 : 0

  name                           = "diag-${var.names["firewall"]}"
  target_resource_id             = azurerm_firewall.this[0].id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

# --- Optional: Azure Bastion (cost-gated) ----------------------------------

resource "azurerm_subnet" "bastion" {
  count = var.enable_bastion ? 1 : 0

  name                 = "AzureBastionSubnet" # name required by Azure
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.bastion_subnet_prefix]
}

# Azure Bastion only works with an NSG that allows its control-plane and
# session traffic. These are the rules Microsoft documents for
# AzureBastionSubnet; nothing else is allowed in.
locals {
  bastion_rules = [
    { name = "allow-https-inbound", direction = "Inbound", priority = 120, source = "Internet", destination = "*", ports = ["443"] },
    { name = "allow-gateway-manager-inbound", direction = "Inbound", priority = 130, source = "GatewayManager", destination = "*", ports = ["443"] },
    { name = "allow-load-balancer-inbound", direction = "Inbound", priority = 140, source = "AzureLoadBalancer", destination = "*", ports = ["443"] },
    { name = "allow-bastion-host-inbound", direction = "Inbound", priority = 150, source = "VirtualNetwork", destination = "VirtualNetwork", ports = ["8080", "5701"] },
    { name = "allow-ssh-rdp-outbound", direction = "Outbound", priority = 100, source = "*", destination = "VirtualNetwork", ports = ["22", "3389"] },
    { name = "allow-azure-cloud-outbound", direction = "Outbound", priority = 110, source = "*", destination = "AzureCloud", ports = ["443"] },
    { name = "allow-bastion-host-outbound", direction = "Outbound", priority = 120, source = "VirtualNetwork", destination = "VirtualNetwork", ports = ["8080", "5701"] },
    { name = "allow-session-info-outbound", direction = "Outbound", priority = 130, source = "*", destination = "Internet", ports = ["80"] },
  ]
}

resource "azurerm_network_security_group" "bastion" {
  count = var.enable_bastion ? 1 : 0

  name                = "${var.names["network_security_group"]}-bastion"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  dynamic "security_rule" {
    for_each = local.bastion_rules

    content {
      name                       = security_rule.value.name
      priority                   = security_rule.value.priority
      direction                  = security_rule.value.direction
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_ranges    = security_rule.value.ports
      source_address_prefix      = security_rule.value.source
      destination_address_prefix = security_rule.value.destination
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "bastion" {
  count = var.enable_bastion ? 1 : 0

  subnet_id                 = azurerm_subnet.bastion[0].id
  network_security_group_id = azurerm_network_security_group.bastion[0].id
}

resource "azurerm_public_ip" "bastion" {
  count = var.enable_bastion ? 1 : 0

  name                = "${var.names["public_ip"]}-bastion"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "this" {
  count = var.enable_bastion ? 1 : 0

  name                = var.names["bastion"]
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "Basic"
  tags                = var.tags

  ip_configuration {
    name                 = "ipconfig"
    subnet_id            = azurerm_subnet.bastion[0].id
    public_ip_address_id = azurerm_public_ip.bastion[0].id
  }
}
