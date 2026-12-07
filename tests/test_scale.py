"""120 apps: no overlapping ranges, every subnet inside its spoke, stable on reorder,
and every generated name inside Azure's length limits."""

import ipaddress
import json
import random
import re
from pathlib import Path

from conftest import app_row
from tools.lzconfig import rules
from tools.lzconfig.__main__ import main

PATTERNS = ["iaas", "paas", "serverless"]
SIZES = ["/24", "/24", "/24", "/23", "/22"]


def fleet(count=120):
    rows = []
    for i in range(count):
        pattern = PATTERNS[i % 3]
        env = ["dev", "test", "prod"][i % 3 if pattern != "serverless" else 0]
        rows.append(app_row(f"app{i:03d}", env=env, pattern=pattern,
                            spoke_size=SIZES[i % len(SIZES)]))
    return rows


def load_all(root):
    apps = {}
    for f in sorted((root / "config/generated/apps").glob("*.tfvars.json")):
        apps[f.name] = json.loads(f.read_text())
    return apps


def test_120_apps_get_unique_ranges_inside_the_pool(repo):
    repo.write(fleet())
    assert main(["--root", str(repo.root), "generate"]) == 0
    apps = load_all(repo.root)
    assert len(apps) == 120
    pool = ipaddress.ip_network("10.64.0.0/12")
    hub = ipaddress.ip_network("10.0.0.0/22")
    spokes = []
    for name, data in apps.items():
        spoke = ipaddress.ip_network(data["network"]["address_space"])
        assert spoke.subnet_of(pool) and not spoke.overlaps(hub), name
        subnets = [ipaddress.ip_network(s["address_prefix"]) for s in data["network"]["subnets"].values()]
        for s in subnets:
            assert s.subnet_of(spoke), name
        for i, a in enumerate(subnets):
            for b in subnets[i + 1:]:
                assert not a.overlaps(b), name
        spokes.append(spoke)
    for i, a in enumerate(spokes):
        for b in spokes[i + 1:]:
            assert not a.overlaps(b)


def test_reordering_rows_does_not_move_any_range(repo):
    rows = fleet()
    repo.write(rows)
    main(["--root", str(repo.root), "generate"])
    before = (repo.root / "config/ipam.lock.json").read_text()
    random.Random(7).shuffle(rows)
    repo.write(rows)
    assert main(["--root", str(repo.root), "check"]) == 0
    assert (repo.root / "config/ipam.lock.json").read_text() == before


def test_names_fit_azure_limits():
    """Longest prefix + longest app name must still fit the tightest Azure limits."""
    naming = Path(__file__).resolve().parents[1] / "modules/naming/main.tf"
    text = naming.read_text()
    longest_region = max(rules.REGIONS.values(), key=len)
    prefix, app = "a" * rules.MAX_PREFIX, "b" * rules.MAX_APP_NAME
    # Storage: st<prefix><app><env letter><4 hash chars>, max 24, lowercase alphanumeric.
    assert len(f"st{prefix}{app}p" + "abcd") <= 24
    # Key Vault: kv<prefix><app><env letter><4 hash>, max 24.
    assert len(f"kv{prefix}{app}p" + "abcd") <= 24
    # The naming module must use the same short forms the test assumes.
    assert 'substr(var.environment, 0, 1)' in text
    assert len(f"rg-{prefix}-{app}-prod-{longest_region}") <= 90


def test_region_codes_match_the_naming_module():
    naming = Path(__file__).resolve().parents[1] / "modules/naming/main.tf"
    found = dict(re.findall(r'^\s+(\w+)\s+=\s+"(\w+)"\s*$', naming.read_text().split("region_codes")[1].split("}")[0], re.M))
    assert found == rules.REGIONS
