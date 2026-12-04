# Subscription and identity come from the environment (ARM_SUBSCRIPTION_ID,
# ARM_CLIENT_ID, ARM_TENANT_ID, ARM_USE_OIDC in CI; `az login` locally),
# so nothing secret is stored in this repository.
provider "azurerm" {
  # Resource providers are registered once by an administrator (RUNBOOK step 3).
  # This lets the read-only plan identity run without registration rights.
  resource_provider_registrations = "none"

  # Use Entra ID, not storage account keys, for any data-plane storage calls.
  storage_use_azuread = true

  features {
    key_vault {
      # Never purge a vault on destroy; purge protection would block it anyway.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }

    resource_group {
      # Refuse to delete a resource group that still holds resources
      # Terraform does not know about.
      prevent_deletion_if_contains_resources = true
    }
  }
}
