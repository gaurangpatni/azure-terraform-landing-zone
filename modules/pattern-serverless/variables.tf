variable "names" {
  description = "Names from the naming module."
  type        = map(string)
}

variable "environment" {
  description = "dev, test or prod. prod uses zone-redundant storage."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "App resource group."
  type        = string
}

variable "subnet_ids" {
  description = "Subnet role => ID. Needs functions and data."
  type        = map(string)
}

variable "size" {
  description = "small, medium or large."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Zone key => hub private DNS zone ID. Needs sites, blob, queue and table."
  type        = map(string)
}

variable "database_endpoint" {
  description = "Cosmos DB endpoint. Empty when there is no database."
  type        = string
  default     = ""
}

variable "app_insights_connection_string" {
  description = "Application Insights connection string."
  type        = string
  sensitive   = true
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives diagnostic logs."
  type        = string
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
}
