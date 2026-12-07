output "principal_id" {
  description = "Managed identity both apps use."
  value       = azurerm_user_assigned_identity.this.principal_id
}

output "web_hostname" {
  description = "Web app host name. Resolves to its private endpoint inside the landing zone."
  value       = azurerm_linux_web_app.this["web"].default_hostname
}
