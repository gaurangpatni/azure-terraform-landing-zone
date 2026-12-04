variable "subscription_id" {
  description = "Subscription resource ID (`/subscriptions/<guid>`) where the policies are assigned."
  type        = string

  validation {
    condition     = can(regex("^/subscriptions/[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "subscription_id must look like /subscriptions/<guid>."
  }
}

variable "name_prefix" {
  description = "Prefix for assignment names, for example `pa-lz-platform`."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.name_prefix))
    error_message = "name_prefix must be 3-30 lowercase letters, digits or hyphens."
  }
}

variable "allowed_locations" {
  description = "Regions where resources and resource groups may be created."
  type        = list(string)

  validation {
    condition     = length(var.allowed_locations) > 0
    error_message = "allowed_locations must contain at least one region."
  }
}

variable "required_tags" {
  description = "Tag keys every resource group must carry. One assignment is created per tag."
  type        = set(string)
  default     = ["owner", "environment", "cost-centre", "data-classification"]
}

variable "deny_public_ip_on_nic" {
  description = "Block network interfaces with a public IP. Inbound access should go through Bastion or a load balancer."
  type        = bool
  default     = true
}

variable "key_vault_deletion_protection_effect" {
  description = "Effect for the Key Vault deletion protection policy: Audit, Deny or Disabled."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Audit", "Deny", "Disabled"], var.key_vault_deletion_protection_effect)
    error_message = "key_vault_deletion_protection_effect must be Audit, Deny or Disabled."
  }
}

variable "enforce" {
  description = "true blocks non-compliant changes. false reports them only (DoNotEnforce), useful when rolling out to an existing subscription."
  type        = bool
  default     = true
}
