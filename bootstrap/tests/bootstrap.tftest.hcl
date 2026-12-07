# Plan test with a mocked provider, reading the real generated platform file.

mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-tfstate" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-tfstate/providers/Microsoft.Storage/storageAccounts/st" }
  }
  mock_resource "azurerm_storage_container" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-tfstate/providers/Microsoft.Storage/storageAccounts/st/blobServices/default/containers/tfstate" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-tfstate/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id"
      principal_id = "00000000-0000-0000-0000-0000000000aa"
    }
  }
}

variables {
  github_repository = "contoso/azure-landing-zone"
}

run "identities_trust_only_this_repository" {
  command = plan

  assert {
    condition     = azurerm_federated_identity_credential.this["plan-pr"].subject == "repo:contoso/azure-landing-zone:pull_request"
    error_message = "Plan identity must trust pull requests of this repository only."
  }

  assert {
    condition     = azurerm_federated_identity_credential.this["deploy-prod"].subject == "repo:contoso/azure-landing-zone:environment:prod"
    error_message = "Deploy identity must trust named GitHub environments only."
  }

  assert {
    condition     = length(azurerm_federated_identity_credential.this) == 6
    error_message = "Expected pull-request + main-branch plan credentials and 4 environment credentials."
  }
}

run "state_storage_has_no_keys_and_keeps_history" {
  command = plan

  assert {
    condition     = azurerm_storage_account.state.shared_access_key_enabled == false && azurerm_storage_account.state.blob_properties[0].versioning_enabled
    error_message = "State storage must disable shared keys and keep blob versions."
  }
}

run "deploy_identity_cannot_grant_owner" {
  command = plan

  assert {
    condition = alltrue([
      for k, a in azurerm_role_assignment.deploy :
      a.role_definition_name != "Role Based Access Control Administrator" || strcontains(a.condition, "8e3af657-a8ff-443c-a75c-2fe8c4bcb635")
    ])
    error_message = "Role Based Access Control Administrator must carry the condition that blocks Owner."
  }

  assert {
    condition     = !contains([for a in azurerm_role_assignment.deploy : a.role_definition_name], "Owner")
    error_message = "The deploy identity must never be Owner."
  }
}
