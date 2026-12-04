output "id" {
  description = "Budget resource ID."
  value       = azurerm_consumption_budget_subscription.this.id
}

output "notification_count" {
  description = "Number of alert rules on the budget."
  value       = length(local.notifications)
}
