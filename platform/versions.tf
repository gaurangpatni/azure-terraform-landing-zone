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

  # Filled in by the pipeline with -backend-config (storage account from bootstrap).
  backend "azurerm" {}
}

provider "azurerm" {
  subscription_id     = var.platform_subscription_id
  storage_use_azuread = true
  features {}
}

provider "azapi" {}
