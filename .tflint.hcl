# TFLint configuration, used by CI with `tflint --recursive`.
# Run locally: tflint --init && tflint --recursive --config "$(pwd)/.tflint.hcl"

config {
  # Lint module calls too, so env roots are checked with real module inputs.
  call_module_type = "local"
}

# Built-in Terraform language rules. "all" includes naming conventions,
# documented variables and outputs, and standard module structure.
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

# Not used: prevent_destroy cannot be switched per environment, so it would
# block the documented dev teardown. Key Vault data is protected instead by
# purge protection plus soft delete (recoverable for up to 90 days), and
# destroys only run through the approval-gated deploy workflow.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}
