"""Workbook -> generated files: happy path, every validation rule, the CI check."""

import json

import pytest

from conftest import app_row
from tools.lzconfig.__main__ import changed_targets, main


def run(repo, *args):
    return main(["--root", str(repo.root), *args])


def read_json(repo, rel):
    return json.loads((repo.root / rel).read_text())


def test_example_workbook_generates_and_checks(repo):
    repo.write()
    assert run(repo, "generate") == 0
    assert run(repo, "check") == 0
    shop = read_json(repo, "config/generated/apps/shop-prod.tfvars.json")
    assert shop["app"]["pattern"] == "iaas"
    assert set(shop["network"]["subnets"]) == {"web", "app", "data", "appgw"}
    platform = read_json(repo, "config/generated/platform.tfvars.json")
    # Zones are the union of what the apps need, plus Key Vault and blob.
    assert set(platform["private_dns_zones"]) == {
        "keyvault", "blob", "queue", "table", "sites", "sqlserver", "postgresql", "cosmosdb"}


def test_check_fails_when_generated_file_is_edited_by_hand(repo, capsys):
    repo.write()
    run(repo, "generate")
    path = repo.root / "config/generated/apps/crm-dev.tfvars.json"
    path.write_text(path.read_text().replace('"small"', '"large"'))
    assert run(repo, "check") == 1
    assert "crm-dev.tfvars.json" in capsys.readouterr().out


def test_check_fails_when_workbook_changes_without_generate(repo):
    repo.write([app_row("crm")])
    run(repo, "generate")
    repo.write([app_row("crm"), app_row("billing")])
    assert run(repo, "check") == 1


@pytest.mark.parametrize("over, message", [
    ({"app_name": "CRM"}, "app_name 'CRM'"),
    ({"app_name": "averyveryverylongname"}, "app_name"),
    ({"environment": "qa"}, "environment must be one of"),
    ({"database": "cosmosdb"}, "a paas app can use database"),
    ({"instance_count": 0}, "instance_count must be 1-10"),
    ({"instance_count": "two"}, "instance_count must be a whole number"),
    ({"owner_email": "not-an-email"}, "owner_email"),
    ({"admin_group_object_id": "abc"}, "admin_group_object_id"),
    ({"subscription_id": "123"}, "subscription_id must be blank or a GUID"),
    ({"spoke_size": "/25"}, "spoke_size must be one of"),
    ({"cost_centre": "CC 1"}, "cost_centre"),
])
def test_bad_rows_are_rejected_with_the_row_number(repo, capsys, over, message):
    repo.write([app_row("crm", **over)])
    assert run(repo, "generate") == 2
    out = capsys.readouterr().out
    assert "Apps row 2" in out and message in out


def test_pattern_rules(repo, capsys):
    repo.write([
        app_row("fn", pattern="serverless", public_ingress="appgw-waf"),
        app_row("web", env="prod", pattern="iaas", instance_count=1),
    ])
    assert run(repo, "generate") == 2
    out = capsys.readouterr().out
    assert "serverless app cannot use public_ingress" in out
    assert "prod iaas apps need instance_count 2" in out


def test_duplicate_app_environment_is_rejected(repo, capsys):
    repo.write([app_row("crm"), app_row("crm")])
    assert run(repo, "generate") == 2
    assert "crm-dev is already defined on row 2" in capsys.readouterr().out


@pytest.mark.parametrize("over, message", [
    ({"org_prefix": "Contoso"}, "org_prefix"),
    ({"primary_location": "mars"}, "primary_location"),
    ({"allowed_locations": "centralus"}, "must include primary_location"),
    ({"hub_address_space": "10.0.0.0/24"}, "must be a /22"),
    ({"spoke_address_pool": "10.0.0.0/12"}, "overlaps"),
    ({"spoke_address_pool": "8.8.0.0/16"}, "private range"),
    ({"platform_subscription_id": "x"}, "platform_subscription_id must be a GUID"),
    ({"log_retention_days": 7}, "log_retention_days must be 30-730"),
    ({"alert_email": ""}, "alert_email is empty"),
])
def test_bad_platform_values_are_rejected(repo, capsys, over, message):
    repo.write([app_row("crm")], platform=over)
    assert run(repo, "generate") == 2
    assert message in capsys.readouterr().out


def test_own_subscription_column(repo):
    sub = "22222222-2222-2222-2222-222222222222"
    repo.write([app_row("crm", subscription_id=sub), app_row("hr")])
    run(repo, "generate")
    assert read_json(repo, "config/generated/apps/crm-dev.tfvars.json")["app"]["subscription_id"] == sub
    hr = read_json(repo, "config/generated/apps/hr-dev.tfvars.json")
    assert hr["app"]["subscription_id"] == "00000000-0000-0000-0000-000000000002"
    platform = read_json(repo, "config/generated/platform.tfvars.json")
    assert sub in platform["app_subscription_ids"]


def test_removed_row_keeps_its_range_until_released(repo):
    repo.write([app_row("crm"), app_row("hr")])
    run(repo, "generate")
    hr_range = read_json(repo, "config/ipam.lock.json")["allocations"]["hr-dev"]["cidr"]
    repo.write([app_row("crm")])
    run(repo, "generate")
    lock = read_json(repo, "config/ipam.lock.json")
    assert lock["allocations"]["hr-dev"] == {"cidr": hr_range, "status": "retired"}
    assert not (repo.root / "config/generated/apps/hr-dev.tfvars.json").exists()
    # A new app must not get the retired range.
    repo.write([app_row("crm"), app_row("pay")])
    run(repo, "generate")
    assert read_json(repo, "config/ipam.lock.json")["allocations"]["pay-dev"]["cidr"] != hr_range
    assert run(repo, "release", "hr-dev") == 0
    assert "hr-dev" not in read_json(repo, "config/ipam.lock.json")["allocations"]


def test_release_refuses_an_active_app(repo, capsys):
    repo.write([app_row("crm")])
    run(repo, "generate")
    assert run(repo, "release", "crm-dev") == 2
    assert "still in the workbook" in capsys.readouterr().out


def test_resizing_a_live_spoke_is_refused(repo, capsys):
    repo.write([app_row("crm")])
    run(repo, "generate")
    repo.write([app_row("crm", spoke_size="/23")])
    assert run(repo, "generate") == 2
    assert "spoke_size changed from /24 to /23" in capsys.readouterr().out


def test_pool_exhaustion_is_reported(repo, capsys):
    repo.write([app_row(f"a{i}", spoke_size="/22") for i in range(5)],
               platform={"spoke_address_pool": "10.64.0.0/20"})
    assert run(repo, "generate") == 2
    assert "no free /22 left" in capsys.readouterr().out


def test_matrix_selects_only_what_changed(repo):
    repo.write()
    run(repo, "generate")
    one = changed_targets(repo.root, ["config/generated/apps/crm-dev.tfvars.json", "README.md"])
    assert one["platform"] is False
    assert one["apps"] == [{
        "key": "crm-dev", "environment": "dev", "root": "application",
        "var_file": "../config/generated/apps/crm-dev.tfvars.json", "state_key": "apps/crm-dev.tfstate",
    }]
    assert one["targets"] == one["apps"]
    code = changed_targets(repo.root, ["modules/pattern-paas/main.tf"])
    assert [a["key"] for a in code["apps"]] == ["crm-dev", "crm-prod", "events-dev", "shop-prod"]
    assert code["apps"][3]["environment"] == "prod"
    hub = changed_targets(repo.root, ["modules/hub/main.tf"])
    assert hub["apps"] == [] and [t["key"] for t in hub["targets"]] == ["platform"]
    # A deleted app's file is not deployed (destroy is a deliberate manual step).
    assert changed_targets(repo.root, ["config/generated/apps/gone-dev.tfvars.json"])["apps"] == []
