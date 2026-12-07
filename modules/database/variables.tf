variable "engine" {
  description = "sqlserver, postgresql or cosmosdb."
  type        = string

  validation {
    condition     = contains(["sqlserver", "postgresql", "cosmosdb"], var.engine)
    error_message = "engine must be sqlserver, postgresql or cosmosdb."
  }
}

variable "size" {
  description = "small, medium or large. Mapped to a SKU per engine."
  type        = string
}

variable "environment" {
  description = "dev, test or prod. prod turns on zone redundancy and longer backups."
  type        = string
}

variable "names" {
  description = "Names from the naming module."
  type        = map(string)
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "App resource group."
  type        = string
}

variable "subnet_id" {
  description = "Subnet for the private endpoint (the spoke's data subnet)."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Zone key => hub private DNS zone ID."
  type        = map(string)
}

variable "admin_group_object_id" {
  description = "Entra ID group that administers the database."
  type        = string
}

variable "app_principal_ids" {
  description = "Name => principal ID of app identities that need data access (Cosmos DB role assignment). Azure SQL and PostgreSQL users are created by a database admin; see the runbook."
  type        = map(string)
  default     = {}
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives diagnostic logs."
  type        = string
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
}
