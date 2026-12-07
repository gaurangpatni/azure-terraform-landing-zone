# Hub network: the shared entry and exit point every app spoke peers with.
#
# - The VNet and subnets come from Microsoft's verified module (AVM).
# - Azure Firewall and Bastion are created only on the production cost profile;
#   the trial profile leaves them out to stay cheap (see ADR 0004).
# - Private DNS zones live here once; each app links its own spoke to them.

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
    for name, prefix in var.subnets : name => {
      name           = name
      address_prefix = prefix
      # Azure does not allow an NSG on the firewall subnet; the shared private
      # endpoint subnet gets one so endpoint traffic is filtered.
      network_security_group = name == "snet-shared-pe" ? { id = azurerm_network_security_group.shared_pe.id } : null
    }
  }

  diagnostic_settings = {
    law = { workspace_resource_id = var.log_analytics_workspace_id }
  }
}

resource "azurerm_network_security_group" "shared_pe" {
  name                = "${var.names.nsg_prefix}-shared-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  security_rule {
    name                       = "allow-landing-zone-https"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefixes    = [var.address_space, var.spoke_address_pool]
    source_port_range          = "*"
    destination_address_prefix = "VirtualNetwork"
    destination_port_range     = "443"
  }

  security_rule {
    name                       = "deny-other-vnet-inbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_address_prefix      = "VirtualNetwork"
    source_port_range          = "*"
    destination_address_prefix = "VirtualNetwork"
    destination_port_range     = "*"
  }
}

# ---------- Private DNS: one zone per private endpoint type ----------

resource "azurerm_private_dns_zone" "this" {
  for_each = var.private_dns_zones

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "hub" {
  for_each = var.private_dns_zones

  name                  = "link-${var.names.virtual_network}"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.this[each.key].name
  virtual_network_id    = module.vnet.resource_id
  registration_enabled  = false
  tags                  = var.tags
}

# ---------- Azure Firewall (production profile only) ----------

resource "azurerm_public_ip" "firewall" {
  count = var.firewall_enabled ? 1 : 0

  name                = "${var.names.public_ip_prefix}-afw"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = var.zones
  tags                = var.tags
}

resource "azurerm_firewall_policy" "this" {
  count = var.firewall_enabled ? 1 : 0

  name                     = var.names.firewall_policy
  location                 = var.location
  resource_group_name      = var.resource_group_name
  sku                      = "Standard"
  threat_intelligence_mode = "Deny"
  tags                     = var.tags

  #checkov:skip=CKV_AZURE_220:IDPS needs the Premium SKU. Standard is the cost-aware default; ADR 0004 shows the upgrade.
}

# Baseline egress for every spoke. Anything not listed is denied, including
# spoke-to-spoke traffic. Apps that need more get extra rule collections.
resource "azurerm_firewall_policy_rule_collection_group" "baseline" {
  count = var.firewall_enabled ? 1 : 0

  name               = "baseline"
  firewall_policy_id = azurerm_firewall_policy.this[0].id
  priority           = 100

  network_rule_collection {
    name     = "azure-platform"
    priority = 100
    action   = "Allow"

    rule {
      name                  = "monitor-and-entra"
      protocols             = ["TCP"]
      source_addresses      = [var.spoke_address_pool]
      destination_addresses = ["AzureMonitor", "AzureActiveDirectory"]
      destination_ports     = ["443"]
    }
  }

  application_rule_collection {
    name     = "os-updates"
    priority = 200
    action   = "Allow"

    rule {
      name              = "ubuntu"
      source_addresses  = [var.spoke_address_pool]
      destination_fqdns = ["*.ubuntu.com", "packages.microsoft.com"]

      protocols {
        type = "Https"
        port = 443
      }
      protocols {
        type = "Http"
        port = 80
      }
    }
  }
}

resource "azurerm_firewall" "this" {
  count = var.firewall_enabled ? 1 : 0

  name                = var.names.firewall
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.this[0].id
  zones               = var.zones
  tags                = var.tags

  ip_configuration {
    name                 = "primary"
    subnet_id            = module.vnet.subnets["AzureFirewallSubnet"].resource_id
    public_ip_address_id = azurerm_public_ip.firewall[0].id
  }

  depends_on = [azurerm_firewall_policy_rule_collection_group.baseline]

  #checkov:skip=CKV_AZURE_216:Threat intelligence is set to Deny on the attached firewall policy, which overrides this field.
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  count = var.firewall_enabled ? 1 : 0

  name                           = "to-log-analytics"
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

# ---------- Azure Bastion (production profile only) ----------

resource "azurerm_public_ip" "bastion" {
  count = var.bastion_enabled ? 1 : 0

  name                = "${var.names.public_ip_prefix}-bas"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "this" {
  count = var.bastion_enabled ? 1 : 0

  name                = var.names.bastion
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Basic"
  tags                = var.tags

  ip_configuration {
    name                 = "primary"
    subnet_id            = module.vnet.subnets["AzureBastionSubnet"].resource_id
    public_ip_address_id = azurerm_public_ip.bastion[0].id
  }
}
