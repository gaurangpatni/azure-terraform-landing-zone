variable "names" {
  description = "Names from the naming module (app = hub, environment = platform)."
  type        = map(string)
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_id" {
  description = "ID of the connectivity resource group."
  type        = string
}

variable "resource_group_name" {
  description = "Name of the connectivity resource group."
  type        = string
}

variable "address_space" {
  description = "Hub range, a /22."
  type        = string
}

variable "subnets" {
  description = "Subnet name => prefix, cut by tools/lzconfig from the hub range."
  type        = map(string)

  validation {
    condition     = alltrue([for n in ["AzureFirewallSubnet", "AzureBastionSubnet", "snet-shared-pe"] : contains(keys(var.subnets), n)])
    error_message = "subnets must include AzureFirewallSubnet, AzureBastionSubnet and snet-shared-pe."
  }
}

variable "spoke_address_pool" {
  description = "Range all app spokes come from. Used in firewall and NSG rules."
  type        = string
}

variable "private_dns_zones" {
  description = "Key => private DNS zone name."
  type        = map(string)
}

variable "firewall_enabled" {
  description = "Create Azure Firewall (production profile)."
  type        = bool
}

variable "bastion_enabled" {
  description = "Create Azure Bastion (production profile)."
  type        = bool
}

variable "zones" {
  description = "Availability zones for the firewall and its public IP. Empty list = no zones."
  type        = list(string)
  default     = []
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives diagnostic logs."
  type        = string
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
}
