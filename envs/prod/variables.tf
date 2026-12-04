variable "workload" {
  description = "Short name used in every resource name. Must match the platform root."
  type        = string
  default     = "lz"
}

variable "location" {
  description = "Azure region. Must match the platform root so the hub can be found."
  type        = string
  default     = "eastus2"
}

variable "owner" {
  description = "Team accountable for this environment (owner tag)."
  type        = string
}

variable "cost_centre" {
  description = "Finance cost-centre code (cost-centre tag), for example CC-1042."
  type        = string
}

variable "data_classification" {
  description = "Highest data classification stored in this environment."
  type        = string
  default     = "confidential"
}

variable "hub_firewall_private_ip" {
  description = "Private IP of the hub firewall (platform output firewall_private_ip). Null means no forced tunnelling."
  type        = string
  default     = null
}
