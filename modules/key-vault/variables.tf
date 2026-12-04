variable "name" {
  description = "Key Vault name. Globally unique, 3-24 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{1,22}[a-zA-Z0-9]$", var.name)) && !strcontains(var.name, "--")
    error_message = "name must be 3-24 characters, start with a letter, end with a letter or digit, and contain no double hyphens."
  }
}

variable "resource_group_name" {
  description = "Resource group for the vault."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "sku_name" {
  description = "standard or premium (premium adds HSM-backed keys)."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["standard", "premium"], var.sku_name)
    error_message = "sku_name must be standard or premium."
  }
}

variable "soft_delete_retention_days" {
  description = "Days a deleted vault or secret can be recovered. Cannot be changed after creation."
  type        = number
  default     = 90

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "public_network_access_enabled" {
  description = "Allow access over the public endpoint. Off by default: use the private endpoint."
  type        = bool
  default     = false
}

variable "allowed_ip_ranges" {
  description = "Public IP ranges allowed through the firewall when public access is enabled, for example a build agent."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.allowed_ip_ranges : can(cidrhost(c, 0))])
    error_message = "allowed_ip_ranges must be CIDR blocks, for example 203.0.113.10/32."
  }
}

variable "private_endpoint" {
  description = "Create a private endpoint in this subnet and register it in this private DNS zone. Null skips it."
  type = object({
    subnet_id           = string
    private_dns_zone_id = string
    name                = string
  })
  default = null
}

variable "enable_diagnostics" {
  description = "Send audit logs and metrics to log_analytics_workspace_id."
  type        = bool
  default     = true
}

variable "log_analytics_workspace_id" {
  description = "Workspace for Key Vault audit logs. Required when enable_diagnostics is true."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to every resource in the module."
  type        = map(string)
}
