# Naming and tagging rules for the whole landing zone.
# This module creates no resources. It only computes names and tags, so every
# environment gets the same convention and the logic can be unit-tested
# without an Azure connection.
#
# Pattern: <type>-<workload>-<environment>-<region code>-<instance>
# Example: vnet-lz-prod-eus2-001

locals {
  region_codes = {
    eastus2            = "eus2"
    centralus          = "cus"
    westeurope         = "weu"
    germanywestcentral = "gwc"
    centralindia       = "inc"
  }

  # Short environment codes are only used where Azure limits the name length.
  environment_codes = {
    platform = "plt"
    dev      = "dev"
    prod     = "prd"
  }

  region_code = local.region_codes[var.location]
  base        = "${var.workload}-${var.environment}-${local.region_code}"

  # Key Vault and Storage names are global, so they get a short hash suffix.
  unique_suffix = substr(sha1(var.unique_seed == "" ? local.base : var.unique_seed), 0, 4)

  names = {
    resource_group_prefix  = "rg-${local.base}"
    virtual_network        = "vnet-${local.base}-${var.instance}"
    network_security_group = "nsg-${local.base}"
    route_table            = "rt-${local.base}-${var.instance}"
    log_analytics          = "log-${local.base}-${var.instance}"
    key_vault              = "kv-${var.workload}-${local.environment_codes[var.environment]}-${local.unique_suffix}"
    private_endpoint       = "pe-${local.base}"
    firewall               = "afw-${local.base}-${var.instance}"
    firewall_policy        = "afwp-${local.base}-${var.instance}"
    bastion                = "bas-${local.base}-${var.instance}"
    public_ip              = "pip-${local.base}"
    budget                 = "budget-${local.base}"
    policy_assignment      = "pa-${var.workload}-${var.environment}"
  }

  # The four business tags. Azure Policy requires these on every resource group.
  mandatory_tags = {
    owner               = var.owner
    environment         = var.environment
    cost-centre         = var.cost_centre
    data-classification = var.data_classification
  }

  # Added to every resource as well, but not enforced by policy.
  standard_tags = {
    workload   = var.workload
    managed-by = "terraform"
  }

  # Mandatory tags are merged last so extra_tags can never override them.
  tags = merge(var.extra_tags, local.standard_tags, local.mandatory_tags)
}
