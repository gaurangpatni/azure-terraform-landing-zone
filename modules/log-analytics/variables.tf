variable "name" {
  description = "Log Analytics workspace name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9-]{2,61}[A-Za-z0-9]$", var.name))
    error_message = "name must be 4-63 characters: letters, digits and hyphens, not starting or ending with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Resource group that holds the workspace."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "retention_in_days" {
  description = "How long logs are kept in the interactive tier. 30 days is included in the ingestion price."
  type        = number
  default     = 30

  validation {
    condition     = var.retention_in_days >= 30 && var.retention_in_days <= 730
    error_message = "retention_in_days must be between 30 and 730."
  }
}

variable "daily_quota_gb" {
  description = "Daily ingestion cap in GB. -1 means no cap. A cap protects the budget from a noisy resource."
  type        = number
  default     = -1

  validation {
    condition     = var.daily_quota_gb == -1 || var.daily_quota_gb >= 0.023
    error_message = "daily_quota_gb must be -1 (no cap) or at least 0.023."
  }
}

variable "export_activity_log" {
  description = "Send the subscription Activity Log (who changed what) to this workspace."
  type        = bool
  default     = true
}

variable "subscription_id" {
  description = "Subscription resource ID (`/subscriptions/<guid>`). Required when export_activity_log is true."
  type        = string
  default     = null

  validation {
    condition     = var.subscription_id == null || can(regex("^/subscriptions/[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "subscription_id must look like /subscriptions/<guid>."
  }
}

variable "tags" {
  description = "Tags applied to the workspace."
  type        = map(string)
}
