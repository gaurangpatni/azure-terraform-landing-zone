output "github_variables" {
  description = "Copy these into GitHub > Settings > Secrets and variables > Actions > Variables (none of them is a secret)."
  value = {
    AZURE_TENANT_ID         = azurerm_user_assigned_identity.this["deploy"].tenant_id
    AZURE_SUBSCRIPTION_ID   = local.config.platform_subscription_id
    AZURE_CLIENT_ID_PLAN    = azurerm_user_assigned_identity.this["plan"].client_id
    AZURE_CLIENT_ID_DEPLOY  = azurerm_user_assigned_identity.this["deploy"].client_id
    TFSTATE_RESOURCE_GROUP  = azurerm_resource_group.this.name
    TFSTATE_STORAGE_ACCOUNT = azurerm_storage_account.state.name
    TFSTATE_CONTAINER       = azurerm_storage_container.state.name
  }
}
