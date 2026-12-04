output "id" {
  description = "Resource ID of the workspace. Pass this to diagnostic settings in other modules."
  value       = azurerm_log_analytics_workspace.this.id
}

output "name" {
  description = "Workspace name."
  value       = azurerm_log_analytics_workspace.this.name
}

output "workspace_id" {
  description = "Workspace (customer) ID, used by agents and some queries."
  value       = azurerm_log_analytics_workspace.this.workspace_id
}
