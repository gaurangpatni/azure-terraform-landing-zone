# Remote state in Azure Storage, locked with a blob lease during every run.
# Partial configuration: the storage account details and the state key are
# passed to `terraform init` with -backend-config. See docs/RUNBOOK.md, steps 4 and 6.
# Expected key for this root: platform.tfstate
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
