variable "workload" {
  description = "Short name used in every resource name."
  type        = string
  default     = "lz"
}

variable "location" {
  description = "Primary Azure region."
  type        = string
  default     = "eastus2"
}

variable "allowed_locations" {
  description = "Regions allowed by Azure Policy for the whole subscription."
  type        = list(string)
  default     = ["eastus2", "centralus"]
}

variable "owner" {
  description = "Team accountable for the platform resources (owner tag)."
  type        = string
}

variable "cost_centre" {
  description = "Finance cost-centre code (cost-centre tag), for example CC-1042."
  type        = string
}

variable "data_classification" {
  description = "Highest data classification stored in platform resources."
  type        = string
  default     = "internal"
}

variable "enable_firewall" {
  description = "Deploy Azure Firewall in the hub. Billed hourly; leave false unless you need egress filtering."
  type        = bool
  default     = false
}

variable "enable_bastion" {
  description = "Deploy Azure Bastion in the hub. Billed hourly; leave false unless you need VM access."
  type        = bool
  default     = false
}

variable "policy_enforce" {
  description = "true denies non-compliant changes; false only reports them."
  type        = bool
  default     = true
}

variable "budget_amount" {
  description = "Monthly subscription budget in the billing currency."
  type        = number
  default     = 100
}

variable "budget_contact_emails" {
  description = "Who receives budget alerts."
  type        = list(string)
}
