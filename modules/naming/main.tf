# Naming and tagging rules for every landing zone.
# Creates no resources: it only computes names, so the same convention is used
# everywhere and can be tested without an Azure connection.
#
# Pattern: <type>-<org>-<app>-<environment>-<region code>
# Example: vnet-cnt-crm-prod-eus2
# Globally unique names (Key Vault, storage, SQL, web apps) get a 4-character
# hash of the subscription and app, so two tenants using the same prefix do not
# collide.

locals {
  # Must match REGIONS in tools/lzconfig/rules.py (tests/test_scale.py checks).
  region_codes = {
    eastus2       = "eus2"
    centralus     = "cus"
    westeurope    = "weu"
    northeurope   = "neu"
    uksouth       = "uks"
    centralindia  = "inc"
    southeastasia = "sea"
    australiaeast = "aue"
  }

  region = local.region_codes[var.location]
  base   = "${var.org_prefix}-${var.app}-${var.environment}-${local.region}"
  hash   = substr(sha1("${var.subscription_id}/${local.base}"), 0, 4)
  # One letter for names Azure limits to 24 characters (d, t, p).
  env1 = substr(var.environment, 0, 1)

  names = {
    resource_group   = "rg-${local.base}"
    virtual_network  = "vnet-${local.base}"
    nsg_prefix       = "nsg-${local.base}"
    route_table      = "rt-${local.base}"
    log_analytics    = "log-${local.base}"
    action_group     = "ag-${local.base}"
    budget           = "budget-${local.base}"
    key_vault        = "kv${var.org_prefix}${var.app}${local.env1}${local.hash}"
    storage_account  = "st${var.org_prefix}${var.app}${local.env1}${local.hash}"
    sql_server       = "sql-${local.base}-${local.hash}"
    postgresql       = "psql-${local.base}-${local.hash}"
    cosmosdb         = "cosmos-${local.base}-${local.hash}"
    service_plan     = "asp-${local.base}"
    web_app          = "app-${local.base}-${local.hash}"
    function_app     = "func-${local.base}-${local.hash}"
    vmss_prefix      = "vmss-${local.base}"
    load_balancer    = "lbi-${local.base}"
    app_gateway      = "agw-${local.base}"
    waf_policy       = "waf-${local.base}"
    public_ip_prefix = "pip-${local.base}"
    firewall         = "afw-${local.base}"
    firewall_policy  = "afwp-${local.base}"
    bastion          = "bas-${local.base}"
    identity_prefix  = "id-${local.base}"
    private_endpoint = "pe-${local.base}"
  }
}
