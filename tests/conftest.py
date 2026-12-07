import copy
import sys
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))

from tools.lzconfig import workbook  # noqa: E402

COLUMNS = [k for k, *_ in workbook.APP_COLUMNS]
GROUP = "11111111-1111-1111-1111-111111111111"


def app_row(name, env="dev", pattern="paas", **over):
    defaults = {
        "iaas": ("sqlserver", "appgw-waf"),
        "paas": ("postgresql", "none"),
        "serverless": ("cosmosdb", "none"),
    }[pattern]
    row = {
        "app_name": name, "environment": env, "pattern": pattern,
        "database": defaults[0], "public_ingress": defaults[1], "compute_size": "small",
        "instance_count": 2 if env == "prod" else 1, "spoke_size": "/24",
        "data_classification": "internal", "criticality": "medium",
        "owner_email": f"{name}@example.com", "cost_centre": "CC-1", "budget_monthly": 50,
        "admin_group_object_id": GROUP, "subscription_id": "", "notes": "",
    }
    row.update(over)
    return [row[c] for c in COLUMNS]


@pytest.fixture
def repo(tmp_path):
    """A throwaway repository root; call repo.write(apps=[...], platform={...})."""
    (tmp_path / "config").mkdir()

    class Repo:
        root = tmp_path
        xlsx = tmp_path / "config" / "landing-zone.xlsx"

        def write(self, apps=None, platform=None):
            workbook.build_template(self.xlsx, apps=copy.deepcopy(apps), platform=platform)
            return self

    return Repo()
