"""Write the Terraform input files. Output is sorted and stable, so a pull
request shows only the lines that really changed."""

import json

from . import ipam, rules

def dumps(data):
    return json.dumps(data, indent=2, sort_keys=True) + "\n"


def platform_vars(p, apps):
    needed = set(rules.ALWAYS_ZONES)
    for a in apps:
        needed.update(rules.zones_for_app(a["pattern"], a["database"]))
    app_subscriptions = sorted({a["subscription_id"] for a in apps} | {p["default_app_subscription_id"]})
    return {
        "org_prefix": p["org_prefix"],
        "location": p["location"],
        "allowed_locations": p["allowed_locations"],
        "cost_profile": p["cost_profile"],
        "platform_subscription_id": p["platform_subscription_id"],
        "app_subscription_ids": app_subscriptions,
        "management_group_id": p["management_group_id"],
        "policy_mode": p["policy_mode"],
        "log_retention_days": p["log_retention_days"],
        "budget_monthly": p["platform_budget_monthly"],
        "alert_email": p["alert_email"],
        "hub": {
            "address_space": p["hub_address_space"],
            "subnets": ipam.hub_subnets(p["hub_address_space"]),
        },
        "spoke_address_pool": p["spoke_address_pool"],
        "private_dns_zones": {k: rules.DNS_ZONES[k] for k in sorted(needed)},
        "tags": {
            "owner": p["platform_owner"],
            "cost-centre": p["platform_cost_centre"],
            "environment": "platform",
            "data-classification": "internal",
        },
    }


def app_vars(p, a, cidr):
    return {
        "platform": {
            "org_prefix": p["org_prefix"],
            "location": p["location"],
            "cost_profile": p["cost_profile"],
            "subscription_id": p["platform_subscription_id"],
            "log_retention_days": p["log_retention_days"],
        },
        "app": {
            "name": a["app_name"],
            "environment": a["environment"],
            "pattern": a["pattern"],
            "database": a["database"],
            "public_ingress": a["public_ingress"],
            "compute_size": a["compute_size"],
            "instance_count": a["instance_count"],
            "criticality": a["criticality"],
            "subscription_id": a["subscription_id"],
            "admin_group_object_id": a["admin_group_object_id"],
            "budget_monthly": a["budget_monthly"],
            "alert_email": a["owner_email"],
        },
        "network": {
            "address_space": cidr,
            "subnets": ipam.subnets(cidr, a["pattern"]),
        },
        "private_dns_zones": {
            k: rules.DNS_ZONES[k] for k in rules.zones_for_app(a["pattern"], a["database"])
        },
        "tags": {
            "owner": a["owner_email"],
            "cost-centre": a["cost_centre"],
            "environment": a["environment"],
            "data-classification": a["data_classification"],
            "app": a["app_name"],
            "criticality": a["criticality"],
        },
    }


def render(platform, apps, lock):
    """Return {relative path: file text} for every generated file."""
    files = {
        "config/ipam.lock.json": dumps(lock),
        "config/generated/platform.tfvars.json": dumps(platform_vars(platform, apps)),
    }
    for a in apps:
        cidr = lock["allocations"][a["key"]]["cidr"]
        files[f"config/generated/apps/{a['key']}.tfvars.json"] = dumps(app_vars(platform, a, cidr))
    return files
