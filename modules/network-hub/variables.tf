variable "names" {
  description = "Name map from the naming module (`module.naming.names`)."
  type        = map(string)

  validation {
    condition = alltrue([
      for k in ["virtual_network", "network_security_group", "firewall", "firewall_policy", "bastion", "public_ip"] : contains(keys(var.names), k)
    ])
    error_message = "names must contain virtual_network, network_security_group, firewall, firewall_policy, bastion and public_ip."
  }
}

variable "resource_group_name" {
  description = "Resource group for the hub network."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "address_space" {
  description = "Hub VNet address space. Must not overlap any spoke."
  type        = list(string)

  validation {
    condition     = length(var.address_space) > 0 && alltrue([for c in var.address_space : can(cidrhost(c, 0))])
    error_message = "address_space must contain at least one valid CIDR block, for example 10.0.0.0/22."
  }
}

variable "shared_services_subnet_prefix" {
  description = "Subnet for shared services and private endpoints (for example the platform Key Vault)."
  type        = string

  validation {
    condition     = can(cidrhost(var.shared_services_subnet_prefix, 0))
    error_message = "shared_services_subnet_prefix must be a valid CIDR block."
  }
}

variable "enable_firewall" {
  description = "Deploy Azure Firewall (Standard). Off by default because it is billed per hour even when idle."
  type        = bool
  default     = false
}

variable "firewall_subnet_prefix" {
  description = "Prefix for AzureFirewallSubnet. Azure requires /26 or larger. Used only when enable_firewall is true."
  type        = string
  default     = null

  validation {
    condition     = var.firewall_subnet_prefix == null || (can(cidrhost(var.firewall_subnet_prefix, 0)) && try(tonumber(split("/", var.firewall_subnet_prefix)[1]) <= 26, false))
    error_message = "firewall_subnet_prefix must be a valid CIDR block of /26 or larger."
  }
}

variable "enable_bastion" {
  description = "Deploy Azure Bastion (Basic) for browser-based VM access without public IPs on VMs. Off by default for cost."
  type        = bool
  default     = false
}

variable "bastion_subnet_prefix" {
  description = "Prefix for AzureBastionSubnet. Azure requires /26 or larger. Used only when enable_bastion is true."
  type        = string
  default     = null

  validation {
    condition     = var.bastion_subnet_prefix == null || (can(cidrhost(var.bastion_subnet_prefix, 0)) && try(tonumber(split("/", var.bastion_subnet_prefix)[1]) <= 26, false))
    error_message = "bastion_subnet_prefix must be a valid CIDR block of /26 or larger."
  }
}

variable "private_dns_zones" {
  description = "Private DNS zones hosted in the hub and linked to it. Spokes link to the same zones."
  type        = set(string)
  default     = ["privatelink.vaultcore.azure.net"]
}

variable "log_analytics_workspace_id" {
  description = "Workspace for firewall diagnostic logs. Required when enable_firewall is true."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to every resource in the module."
  type        = map(string)
}
