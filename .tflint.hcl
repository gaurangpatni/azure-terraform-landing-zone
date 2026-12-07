# TFLint configuration, used by CI with `tflint --recursive`.
# Run locally: tflint --init && tflint --recursive --config "$(pwd)/.tflint.hcl"

config {
  # Lint calls to this repository's own modules with their real inputs.
  # The AVM VNet module comes from the registry and is linted by Microsoft.
  call_module_type = "local"
}

# Built-in Terraform language rules: naming, documented variables and outputs,
# standard module structure.
plugin "terraform" {
  enabled = true
  preset  = "all"
}

# Azure-specific rules: invalid SKUs, VM sizes, regions and similar mistakes
# that `terraform validate` cannot catch.
plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# Not used: prevent_destroy cannot be switched per environment, and dev apps
# must be removable through the destroy workflow. Data is protected by Key
# Vault purge protection, database backups and the approval-gated pipeline.
# The state storage account in bootstrap/ does use prevent_destroy.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}
