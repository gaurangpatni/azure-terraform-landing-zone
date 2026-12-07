# Unit tests for the naming module. No provider is involved.

variables {
  org_prefix      = "cnt"
  app             = "crm"
  environment     = "prod"
  location        = "eastus2"
  subscription_id = "00000000-0000-0000-0000-000000000002"
}

run "names_follow_the_convention" {
  command = plan

  assert {
    condition     = output.names.virtual_network == "vnet-cnt-crm-prod-eus2"
    error_message = "VNet name must be vnet-<org>-<app>-<env>-<region>."
  }

  assert {
    condition     = can(regex("^kvcntcrmp[0-9a-f]{4}$", output.names.key_vault))
    error_message = "Key Vault name must use the one-letter environment and a 4-character hash."
  }

  assert {
    condition     = can(regex("^stcntcrmp[0-9a-f]{4}$", output.names.storage_account))
    error_message = "Storage account name must be lowercase letters and digits only."
  }
}

run "longest_inputs_fit_azure_limits" {
  command = plan

  variables {
    org_prefix  = "abcde"
    app         = "abcdefghijkl"
    environment = "test"
    location    = "southeastasia"
  }

  assert {
    condition     = length(output.names.key_vault) <= 24 && length(output.names.storage_account) <= 24
    error_message = "Key Vault and storage account names are limited to 24 characters."
  }

  assert {
    condition     = length(output.names.web_app) <= 60 && length(output.names.cosmosdb) <= 44
    error_message = "Web app (60) or Cosmos DB (44) name is too long."
  }
}

run "hash_changes_with_subscription" {
  command = plan

  variables {
    subscription_id = "00000000-0000-0000-0000-000000000009"
  }

  assert {
    condition     = output.names.key_vault != "kvcntcrmp${substr(sha1("00000000-0000-0000-0000-000000000002/cnt-crm-prod-eus2"), 0, 4)}"
    error_message = "Globally unique names must depend on the subscription."
  }
}

run "unknown_region_is_rejected" {
  command = plan

  variables {
    location = "mars"
  }

  expect_failures = [var.location]
}
