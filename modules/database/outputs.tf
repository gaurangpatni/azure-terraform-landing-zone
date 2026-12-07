output "server_id" {
  description = "ID of the SQL server, PostgreSQL server or Cosmos DB account."
  value       = local.server_id[var.engine]
}

output "endpoint" {
  description = "Host name the app connects to (resolves to the private endpoint)."
  value = {
    sqlserver  = try(azurerm_mssql_server.this[0].fully_qualified_domain_name, null)
    postgresql = try(azurerm_postgresql_flexible_server.this[0].fqdn, null)
    cosmosdb   = try(azurerm_cosmosdb_account.this[0].endpoint, null)
  }[var.engine]
}

output "database_name" {
  description = "Name of the application database."
  value       = "appdb"
}
