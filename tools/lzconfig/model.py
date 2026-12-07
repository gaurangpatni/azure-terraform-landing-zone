"""Check every value from the workbook and turn it into clean, typed data.

All problems are collected and reported together, each with its sheet and row,
so an architect can fix the workbook in one pass.
"""

import ipaddress
import re

from . import rules

GUID = re.compile(r"^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$")
EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
APP_NAME = re.compile(r"^[a-z][a-z0-9]{1,%d}$" % (rules.MAX_APP_NAME - 1))
PREFIX = re.compile(r"^[a-z]{2,%d}$" % rules.MAX_PREFIX)
COST_CENTRE = re.compile(r"^[A-Za-z0-9-]{1,32}$")


class ConfigError(Exception):
    """Raised with every problem found, one per line."""

    def __init__(self, problems):
        self.problems = problems
        super().__init__("\n".join(problems))


def _int(value, low, high, where, name, problems):
    try:
        number = int(value)
        if str(value).strip() != str(number) and not isinstance(value, int):
            raise ValueError
    except (TypeError, ValueError):
        problems.append(f"{where}: {name} must be a whole number, got '{value}'")
        return None
    if not low <= number <= high:
        problems.append(f"{where}: {name} must be {low}-{high}, got {number}")
    return number


def _choice(value, allowed, where, name, problems):
    if value not in allowed:
        problems.append(f"{where}: {name} must be one of {', '.join(allowed)}, got '{value}'")
    return value


def _network(value, where, name, problems):
    try:
        return ipaddress.ip_network(str(value), strict=True)
    except ValueError:
        problems.append(f"{where}: {name} must be a network like 10.0.0.0/22, got '{value}'")
        return None


def check_platform(raw):
    problems = []
    where = "Platform"
    p = {}
    missing = [k for k in (
        "org_prefix", "primary_location", "allowed_locations", "cost_profile",
        "platform_subscription_id", "default_app_subscription_id", "hub_address_space",
        "spoke_address_pool", "policy_mode", "log_retention_days",
        "platform_budget_monthly", "alert_email", "platform_owner", "platform_cost_centre",
    ) if raw.get(k, "") == ""]
    for k in missing:
        problems.append(f"{where}: {k} is empty")
    if missing:
        raise ConfigError(problems)

    p["org_prefix"] = str(raw["org_prefix"])
    if not PREFIX.match(p["org_prefix"]):
        problems.append(f"{where}: org_prefix must be 2-{rules.MAX_PREFIX} lowercase letters")
    p["location"] = _choice(raw["primary_location"], list(rules.REGIONS), where, "primary_location", problems)
    p["allowed_locations"] = sorted({s.strip() for s in str(raw["allowed_locations"]).split(",") if s.strip()})
    for loc in p["allowed_locations"]:
        _choice(loc, list(rules.REGIONS), where, "allowed_locations", problems)
    if p["location"] not in p["allowed_locations"]:
        problems.append(f"{where}: allowed_locations must include primary_location '{p['location']}'")
    p["cost_profile"] = _choice(raw["cost_profile"], rules.COST_PROFILES, where, "cost_profile", problems)
    p["policy_mode"] = _choice(raw["policy_mode"], rules.POLICY_MODES, where, "policy_mode", problems)
    for k in ("platform_subscription_id", "default_app_subscription_id"):
        p[k] = str(raw[k]).lower()
        if not GUID.match(p[k]):
            problems.append(f"{where}: {k} must be a GUID")
    p["management_group_id"] = str(raw.get("management_group_id", "") or "")
    if p["management_group_id"] and not re.match(r"^[A-Za-z0-9._()-]{1,90}$", p["management_group_id"]):
        problems.append(f"{where}: management_group_id has characters Azure does not allow")
    hub = _network(raw["hub_address_space"], where, "hub_address_space", problems)
    pool = _network(raw["spoke_address_pool"], where, "spoke_address_pool", problems)
    if hub and hub.prefixlen != 22:
        problems.append(f"{where}: hub_address_space must be a /22, got /{hub.prefixlen}")
    if pool and not 8 <= pool.prefixlen <= 20:
        problems.append(f"{where}: spoke_address_pool must be between /8 and /20")
    for net, name in ((hub, "hub_address_space"), (pool, "spoke_address_pool")):
        if net and not net.is_private:
            problems.append(f"{where}: {name} must be a private range (RFC 1918)")
    if hub and pool and hub.overlaps(pool):
        problems.append(f"{where}: hub_address_space overlaps spoke_address_pool")
    p["hub_address_space"], p["spoke_address_pool"] = str(hub), str(pool)
    p["log_retention_days"] = _int(raw["log_retention_days"], 30, 730, where, "log_retention_days", problems)
    p["platform_budget_monthly"] = _int(raw["platform_budget_monthly"], 1, 1_000_000, where, "platform_budget_monthly", problems)
    for k in ("alert_email", "platform_owner"):
        p[k] = str(raw[k])
        if not EMAIL.match(p[k]):
            problems.append(f"{where}: {k} must be an email address")
    p["platform_cost_centre"] = str(raw["platform_cost_centre"])
    if not COST_CENTRE.match(p["platform_cost_centre"]):
        problems.append(f"{where}: platform_cost_centre may use letters, digits and '-' only")
    if problems:
        raise ConfigError(problems)
    return p


def check_apps(raw_apps, platform):
    """Validate rows. Returns (apps, warnings). Raises ConfigError on problems."""
    problems, warnings, apps, seen = [], [], [], {}
    for raw in raw_apps:
        where = f"Apps row {raw['_row']}"
        a = {}
        a["app_name"] = str(raw["app_name"])
        if not APP_NAME.match(a["app_name"]):
            problems.append(
                f"{where}: app_name '{a['app_name']}' must be 2-{rules.MAX_APP_NAME} lowercase "
                "letters or digits and start with a letter"
            )
        for key, allowed in (
            ("environment", rules.ENVIRONMENTS), ("pattern", rules.PATTERNS),
            ("database", rules.DATABASES), ("public_ingress", rules.INGRESS),
            ("compute_size", rules.SIZES), ("spoke_size", rules.SPOKE_SIZES),
            ("data_classification", rules.CLASSIFICATIONS), ("criticality", rules.CRITICALITY),
        ):
            a[key] = _choice(raw[key], allowed, where, key, problems)
        a["instance_count"] = _int(raw["instance_count"], 1, 10, where, "instance_count", problems)
        a["budget_monthly"] = _int(raw["budget_monthly"], 1, 1_000_000, where, "budget_monthly", problems)
        a["owner_email"] = str(raw["owner_email"])
        if not EMAIL.match(a["owner_email"]):
            problems.append(f"{where}: owner_email must be an email address")
        a["cost_centre"] = str(raw["cost_centre"])
        if not COST_CENTRE.match(a["cost_centre"]):
            problems.append(f"{where}: cost_centre may use letters, digits and '-' only")
        a["admin_group_object_id"] = str(raw["admin_group_object_id"]).lower()
        if not GUID.match(a["admin_group_object_id"]):
            problems.append(f"{where}: admin_group_object_id must be an Entra ID group object ID (GUID)")
        sub = str(raw["subscription_id"] or "").lower()
        if sub and not GUID.match(sub):
            problems.append(f"{where}: subscription_id must be blank or a GUID")
        a["subscription_id"] = sub or platform["default_app_subscription_id"]
        a["dedicated_subscription"] = bool(sub) and sub != platform["default_app_subscription_id"]

        # Rules that combine columns.
        pattern = a["pattern"]
        if pattern in rules.PATTERN_DATABASES and a["database"] not in rules.PATTERN_DATABASES[pattern]:
            problems.append(
                f"{where}: a {pattern} app can use database "
                f"{' / '.join(sorted(rules.PATTERN_DATABASES[pattern]))}, not '{a['database']}'"
            )
        if pattern in rules.PATTERN_INGRESS and a["public_ingress"] not in rules.PATTERN_INGRESS[pattern]:
            problems.append(f"{where}: a {pattern} app cannot use public_ingress '{a['public_ingress']}'")
        if (a["environment"] == "prod" and pattern in ("iaas", "paas")
                and isinstance(a["instance_count"], int) and a["instance_count"] < 2):
            problems.append(f"{where}: prod {pattern} apps need instance_count 2 or more (one per zone)")
        if a["data_classification"] == "confidential" and a["database"] == "none":
            warnings.append(f"{where}: confidential app without a database - check the classification")
        if a["environment"] == "prod" and platform["cost_profile"] == "trial":
            warnings.append(f"{where}: prod app on the trial profile has no firewall egress control")

        key = f"{a['app_name']}-{a['environment']}"
        if key in seen:
            problems.append(f"{where}: {key} is already defined on row {seen[key]}")
        seen[key] = raw["_row"]
        a["key"] = key
        a["notes"] = str(raw.get("notes", ""))
        apps.append(a)
    if problems:
        raise ConfigError(problems)
    return apps, warnings
