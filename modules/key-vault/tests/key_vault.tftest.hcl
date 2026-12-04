# Unit tests with a mocked azurerm provider: no Azure login needed.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000001"
    }
  }

  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.KeyVault/vaults/kv-lz-dev-1a2b"
    }
  }
}

variables {
  name                       = "kv-lz-dev-1a2b"
  resource_group_name        = "rg-lz-dev-eus2-security"
  location                   = "eastus2"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
  tags = {
    environment = "dev"
  }
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = azurerm_key_vault.this.rbac_authorization_enabled == true
    error_message = "Key Vault must use Azure RBAC."
  }

  assert {
    condition     = azurerm_key_vault.this.purge_protection_enabled == true
    error_message = "Purge protection must be on."
  }

  assert {
    condition     = azurerm_key_vault.this.public_network_access_enabled == false
    error_message = "Public network access must be off by default."
  }

  assert {
    condition     = one(azurerm_key_vault.this.network_acls).default_action == "Deny"
    error_message = "Network ACL default action must be Deny."
  }
}

run "audit_logs_sent_to_workspace" {
  command = plan

  assert {
    condition     = azurerm_monitor_diagnostic_setting.this[0].log_analytics_workspace_id == var.log_analytics_workspace_id
    error_message = "Diagnostic setting must target the central workspace."
  }
}

run "no_private_endpoint_unless_requested" {
  command = plan

  assert {
    condition     = length(azurerm_private_endpoint.this) == 0
    error_message = "No private endpoint expected when private_endpoint is null."
  }
}

run "private_endpoint_when_requested" {
  command = plan

  variables {
    private_endpoint = {
      name                = "pe-lz-dev-eus2-kv"
      subnet_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/snet-private-endpoints"
      private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
    }
  }

  assert {
    condition     = one(azurerm_private_endpoint.this[0].private_service_connection).subresource_names == tolist(["vault"])
    error_message = "Private endpoint must target the vault sub-resource."
  }
}

run "rejects_long_name" {
  command = plan

  variables {
    name = "kv-this-name-is-far-too-long"
  }

  expect_failures = [var.name]
}

run "requires_workspace_for_diagnostics" {
  command = plan

  variables {
    log_analytics_workspace_id = null
  }

  expect_failures = [azurerm_key_vault.this]
}
