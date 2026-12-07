# Every variable here is written by tools/lzconfig into
# config/generated/platform.tfvars.json. Change the Excel workbook, not this file.

variable "org_prefix" {
  description = "2-5 lowercase letters that start every name."
  type        = string
}

variable "location" {
  description = "Region for the hub and management resources."
  type        = string
}

variable "allowed_locations" {
  description = "Regions Azure Policy allows."
  type        = list(string)
}

variable "cost_profile" {
  description = "trial (no firewall or bastion) or production."
  type        = string

  validation {
    condition     = contains(["trial", "production"], var.cost_profile)
    error_message = "cost_profile must be trial or production."
  }
}

variable "platform_subscription_id" {
  description = "Subscription that holds the hub and management resources."
  type        = string
}

variable "app_subscription_ids" {
  description = "Every subscription that hosts app landing zones."
  type        = list(string)
}

variable "management_group_id" {
  description = "Management group for policy assignments. Empty = assign per subscription."
  type        = string
  default     = ""
}

variable "policy_mode" {
  description = "enforce or audit-only."
  type        = string
}

variable "log_retention_days" {
  description = "Log Analytics retention in days."
  type        = number
}

variable "budget_monthly" {
  description = "Monthly budget for the platform resource groups."
  type        = number
}

variable "alert_email" {
  description = "Mailbox for budget and platform alerts."
  type        = string
}

variable "hub" {
  description = "Hub range and its subnets."
  type = object({
    address_space = string
    subnets       = map(string)
  })
}

variable "spoke_address_pool" {
  description = "Range app spokes are cut from."
  type        = string
}

variable "private_dns_zones" {
  description = "Key => private DNS zone name, for every zone any app needs."
  type        = map(string)
}

variable "tags" {
  description = "Tags for platform resources."
  type        = map(string)
}
