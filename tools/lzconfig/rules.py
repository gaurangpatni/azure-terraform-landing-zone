"""Allowed values and per-pattern rules. One place to change them.

The Excel dropdowns, the validator and the tests all read from this file, so a
new region or a new pattern is added here once.
"""

# Region -> short code used in resource names. The Terraform naming module has
# the same map; tests/test_rules.py fails if the two drift apart.
REGIONS = {
    "eastus2": "eus2",
    "centralus": "cus",
    "westeurope": "weu",
    "northeurope": "neu",
    "uksouth": "uks",
    "centralindia": "inc",
    "southeastasia": "sea",
    "australiaeast": "aue",
}

ENVIRONMENTS = ["dev", "test", "prod"]
PATTERNS = ["iaas", "paas", "serverless"]
DATABASES = ["sqlserver", "postgresql", "cosmosdb", "none"]
INGRESS = ["none", "appgw-waf"]
SIZES = ["small", "medium", "large"]
CLASSIFICATIONS = ["public", "internal", "confidential"]
CRITICALITY = ["low", "medium", "high"]
SPOKE_SIZES = ["/24", "/23", "/22"]
COST_PROFILES = ["trial", "production"]
POLICY_MODES = ["enforce", "audit-only"]

# Which databases make sense for each pattern.
PATTERN_DATABASES = {
    "iaas": {"sqlserver", "postgresql", "none"},
    "paas": {"sqlserver", "postgresql", "none"},
    "serverless": {"cosmosdb", "none"},
}

# Which patterns may have a public entry point through Application Gateway WAF.
# Serverless apps stay private (inbound private endpoint only).
PATTERN_INGRESS = {
    "iaas": {"none", "appgw-waf"},
    "paas": {"none", "appgw-waf"},
    "serverless": {"none"},
}

# Subnet layout inside one spoke, written for a /24 spoke.
# (subnet key, prefix length in a /24, index of that block, settings)
# For a /23 or /22 spoke every subnet grows by the same amount, so the layout
# keeps its shape and simply gets more addresses.
_WEB = "Microsoft.Web/serverFarms"
_FLEX = "Microsoft.App/environments"
SUBNET_LAYOUT = {
    "iaas": [
        ("web", 26, 0, {"delegation": None, "route_to_firewall": True}),
        ("app", 26, 1, {"delegation": None, "route_to_firewall": True}),
        ("data", 27, 4, {"delegation": None, "route_to_firewall": True}),
        ("appgw", 26, 3, {"delegation": None, "route_to_firewall": False}),
    ],
    "paas": [
        ("integration", 26, 0, {"delegation": _WEB, "route_to_firewall": True}),
        ("data", 27, 2, {"delegation": None, "route_to_firewall": True}),
        ("appgw", 26, 3, {"delegation": None, "route_to_firewall": False}),
    ],
    "serverless": [
        ("functions", 26, 0, {"delegation": _FLEX, "route_to_firewall": True}),
        ("data", 27, 2, {"delegation": None, "route_to_firewall": True}),
    ],
}

# Hub subnets, written for a /22 hub. Azure requires the exact names
# AzureFirewallSubnet, AzureBastionSubnet and GatewaySubnet.
HUB_LAYOUT = [
    ("AzureFirewallSubnet", 26, 0),
    ("AzureBastionSubnet", 26, 1),
    ("GatewaySubnet", 27, 4),
    ("snet-shared-pe", 27, 5),
]

# Private DNS zones. "always" zones are created for every landing zone.
DNS_ZONES = {
    "keyvault": "privatelink.vaultcore.azure.net",
    "blob": "privatelink.blob.core.windows.net",
    "queue": "privatelink.queue.core.windows.net",
    "table": "privatelink.table.core.windows.net",
    "sites": "privatelink.azurewebsites.net",
    "sqlserver": "privatelink.database.windows.net",
    "postgresql": "privatelink.postgres.database.azure.com",
    "cosmosdb": "privatelink.documents.azure.com",
}
ALWAYS_ZONES = ["keyvault", "blob"]


def zones_for_app(pattern: str, database: str) -> list:
    """DNS zones an app needs for its private endpoints."""
    keys = set(ALWAYS_ZONES)
    if pattern in ("paas", "serverless"):
        keys.add("sites")
    if pattern == "serverless":
        keys.update({"queue", "table"})
    if database != "none":
        keys.add(database)
    return sorted(keys)


# Length limits that come from Azure naming rules.
MAX_APP_NAME = 12  # keeps storage account names (24 chars max) inside the limit
MAX_PREFIX = 5
