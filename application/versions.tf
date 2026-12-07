terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.40.0, < 5.0.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.12.0, < 3.0.0"
    }
  }

  # One state file per app: the pipeline passes -backend-config="key=apps/<app>-<env>.tfstate".
  backend "azurerm" {}
}

# The app's own subscription (shared app subscription or its dedicated one).
provider "azurerm" {
  subscription_id     = var.app.subscription_id
  storage_use_azuread = true

  features {
    key_vault {
      purge_soft_delete_on_destroy = false
    }
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

# The platform subscription: hub lookups, DNS links, reverse peering.
provider "azurerm" {
  alias               = "platform"
  subscription_id     = var.platform.subscription_id
  storage_use_azuread = true
  features {}
}

provider "azapi" {}
