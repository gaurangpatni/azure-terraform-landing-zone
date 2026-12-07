output "principal_id" {
  description = "Managed identity of the function app (given Cosmos DB data access)."
  value       = azurerm_user_assigned_identity.this.principal_id
}

output "function_hostname" {
  description = "Function app host name. Resolves to its private endpoint inside the landing zone."
  value       = azurerm_function_app_flex_consumption.this.default_hostname
}
