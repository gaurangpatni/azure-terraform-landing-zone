variable "name_prefix" {
  description = "Short prefix for assignment names (the org prefix)."
  type        = string
}

variable "management_group_id" {
  description = "Management group name to assign at. Empty = assign at each subscription instead."
  type        = string
  default     = ""
}

variable "subscription_ids" {
  description = "Subscriptions to assign at when no management group is given."
  type        = set(string)
}

variable "allowed_locations" {
  description = "Regions Azure Policy allows."
  type        = list(string)

  validation {
    condition     = length(var.allowed_locations) > 0
    error_message = "allowed_locations must contain at least one region."
  }
}

variable "required_tags" {
  description = "Tags every resource group must carry."
  type        = set(string)
  default     = ["owner", "cost-centre", "environment", "data-classification"]
}

variable "policy_mode" {
  description = "enforce = deny non-compliant deployments. audit-only = report only."
  type        = string

  validation {
    condition     = contains(["enforce", "audit-only"], var.policy_mode)
    error_message = "policy_mode must be enforce or audit-only."
  }
}

variable "assign_security_benchmark" {
  description = "Also assign the Microsoft cloud security benchmark initiative (audit only). Turn off if Defender for Cloud already assigns it."
  type        = bool
  default     = true
}
