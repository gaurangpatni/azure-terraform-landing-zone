"""Give each app a non-overlapping network range and never move it afterwards.

The lock file (config/ipam.lock.json) records every range handed out. Rules:
- An app keeps its range for life, even if rows are reordered in Excel.
- A new app gets the lowest free block of its size inside the pool.
- A removed row keeps its range reserved ("retired") until `release` is run,
  because the network may still exist in Azure until it is destroyed.
- Changing an app's spoke size is refused: a live network cannot be resized
  safely by a tool. Release it and redeploy instead.
"""

import ipaddress

from . import rules
from .model import ConfigError


def empty_lock(pool):
    return {"pool": pool, "allocations": {}}


def allocate(lock, apps, pool):
    """Return a new lock dict. Does not modify the one passed in."""
    pool_net = ipaddress.ip_network(pool)
    if lock["pool"] != pool:
        outside = [
            k for k, v in lock["allocations"].items()
            if not ipaddress.ip_network(v["cidr"]).subnet_of(pool_net)
        ]
        if outside:
            raise ConfigError([
                f"spoke_address_pool changed to {pool} but these apps sit outside it: "
                + ", ".join(sorted(outside))
            ])
    result = {k: dict(v) for k, v in lock["allocations"].items()}
    wanted = {a["key"]: int(a["spoke_size"].lstrip("/")) for a in apps}
    problems = []

    for key, prefix in wanted.items():
        if key in result:
            current = ipaddress.ip_network(result[key]["cidr"])
            if current.prefixlen != prefix:
                problems.append(
                    f"{key}: spoke_size changed from /{current.prefixlen} to /{prefix}. "
                    f"Destroy the app, run `release {key}`, then deploy it again."
                )
            result[key]["status"] = "active"
    if problems:
        raise ConfigError(problems)

    for key in result:
        if key not in wanted:
            result[key]["status"] = "retired"

    taken = [ipaddress.ip_network(v["cidr"]) for v in result.values()]
    # Bigger blocks first keeps the pool tidy; ties broken by name for a stable result.
    new_keys = sorted((k for k in wanted if k not in result), key=lambda k: (wanted[k], k))
    for key in new_keys:
        block = _first_free(pool_net, wanted[key], taken)
        if block is None:
            raise ConfigError([f"{key}: no free /{wanted[key]} left in {pool}. Use a bigger pool."])
        taken.append(block)
        result[key] = {"cidr": str(block), "status": "active"}

    return {"pool": pool, "allocations": dict(sorted(result.items()))}


def _first_free(pool, prefix, taken):
    for candidate in pool.subnets(new_prefix=prefix):
        if not any(candidate.overlaps(t) for t in taken):
            return candidate
    return None


def release(lock, key):
    if key not in lock["allocations"]:
        raise ConfigError([f"{key} is not in the lock file"])
    if lock["allocations"][key]["status"] == "active":
        raise ConfigError([f"{key} is still in the workbook. Remove its row first."])
    allocations = {k: v for k, v in lock["allocations"].items() if k != key}
    return {"pool": lock["pool"], "allocations": allocations}


def subnets(cidr, pattern):
    """Cut a spoke into its subnets using the layout for the pattern."""
    spoke = ipaddress.ip_network(cidr)
    grow = 24 - spoke.prefixlen  # 0 for /24, 1 for /23, 2 for /22
    out = {}
    for key, prefix24, index, settings in rules.SUBNET_LAYOUT[pattern]:
        block = list(spoke.subnets(new_prefix=prefix24 - grow))[index]
        out[key] = {"address_prefix": str(block), **settings}
    return out


def hub_subnets(cidr):
    hub = ipaddress.ip_network(cidr)
    return {
        name: str(list(hub.subnets(new_prefix=prefix))[index])
        for name, prefix, index in rules.HUB_LAYOUT
    }
