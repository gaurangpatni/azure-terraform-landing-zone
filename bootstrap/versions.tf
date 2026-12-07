terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.40.0, < 5.0.0"
    }
  }

  # State starts on the admin's machine. Runbook Part B moves it into the
  # storage account this root creates (terraform init -migrate-state).
}

provider "azurerm" {
  subscription_id     = local.config.platform_subscription_id
  storage_use_azuread = true
  features {}
}
