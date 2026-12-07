terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source                = "hashicorp/azurerm"
      version               = ">= 4.40.0, < 5.0.0"
      configuration_aliases = [azurerm.platform]
    }
    # Used inside the AVM VNet module. Declared here so tests can mock it.
    # tflint-ignore: terraform_unused_required_providers
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.12.0, < 3.0.0"
    }
  }
}
