# Unit tests for the naming module. No provider is involved, so these run
# anywhere `terraform test` runs.

variables {
  workload            = "lz"
  environment         = "prod"
  location            = "eastus2"
  owner               = "platform-team"
  cost_centre         = "CC-1042"
  data_classification = "confidential"
  unique_seed         = "00000000-0000-0000-0000-000000000000"
}

run "names_follow_convention" {
  command = plan

  assert {
    condition     = output.names.virtual_network == "vnet-lz-prod-eus2-001"
    error_message = "VNet name does not match <type>-<workload>-<env>-<region>-<instance>."
  }

  assert {
    condition     = output.names.resource_group_prefix == "rg-lz-prod-eus2"
    error_message = "Resource group prefix is wrong."
  }

  assert {
    condition     = can(regex("^kv-lz-prd-[0-9a-f]{4}$", output.names.key_vault))
    error_message = "Key Vault name must use the short environment code and a 4-character hash."
  }

  assert {
    condition     = length(output.names.key_vault) <= 24
    error_message = "Key Vault names are limited to 24 characters."
  }
}

run "key_vault_name_fits_with_longest_inputs" {
  command = plan

  variables {
    workload    = "abcdefghij"
    environment = "platform"
  }

  assert {
    condition     = length(output.names.key_vault) <= 24
    error_message = "Key Vault name exceeds 24 characters with a 10-character workload."
  }
}

run "mandatory_tags_present" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["owner", "environment", "cost-centre", "data-classification"] : contains(keys(output.tags), k)
    ])
    error_message = "One or more mandatory tags are missing."
  }

  assert {
    condition     = output.tags["managed-by"] == "terraform"
    error_message = "managed-by tag must be terraform."
  }

  assert {
    condition     = output.mandatory_tag_keys == tolist(["cost-centre", "data-classification", "environment", "owner"])
    error_message = "Policy should require exactly the four business tags."
  }
}

run "extra_tags_cannot_override_mandatory" {
  command = plan

  variables {
    extra_tags = {
      environment = "dev"
      project     = "case-portal"
    }
  }

  assert {
    condition     = output.tags["environment"] == "prod"
    error_message = "extra_tags overwrote a mandatory tag."
  }

  assert {
    condition     = output.tags["project"] == "case-portal"
    error_message = "extra_tags were not merged."
  }
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}

run "rejects_bad_cost_centre" {
  command = plan

  variables {
    cost_centre = "finance team"
  }

  expect_failures = [var.cost_centre]
}

run "rejects_unsupported_region" {
  command = plan

  variables {
    location = "mars-north"
  }

  expect_failures = [var.location]
}
