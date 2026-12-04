variable "names" {
  description = "Name map from the naming module (`module.naming.names`)."
  type        = map(string)

  validation {
    condition = alltrue([
      for k in ["virtual_network", "network_security_group", "route_table"] : contains(keys(var.names), k)
    ])
    error_message = "names must contain virtual_network, network_security_group and route_table."
  }
}

variable "resource_group_name" {
  description = "Resource group for the spoke network."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "address_space" {
  description = "Spoke VNet address space. Must not overlap the hub or other spokes."
  type        = list(string)

  validation {
    condition     = length(var.address_space) > 0 && alltrue([for c in var.address_space : can(cidrhost(c, 0))])
    error_message = "address_space must contain at least one valid CIDR block, for example 10.10.0.0/22."
  }
}

variable "subnets" {
  description = "Subnets to create. Key is the short subnet name (used as snet-<key>). Set private_endpoints = true on the subnet that holds private endpoints."
  type = map(object({
    address_prefix    = string
    private_endpoints = optional(bool, false)
  }))

  validation {
    condition     = length(var.subnets) > 0 && alltrue([for s in values(var.subnets) : can(cidrhost(s.address_prefix, 0))])
    error_message = "subnets must contain at least one entry and every address_prefix must be a valid CIDR block."
  }

  validation {
    condition     = alltrue([for k in keys(var.subnets) : can(regex("^[a-z][a-z0-9-]{1,30}$", k))])
    error_message = "Subnet keys must be lowercase letters, digits or hyphens, for example app or private-endpoints."
  }
}

variable "hub_virtual_network_id" {
  description = "Resource ID of the hub VNet to peer with."
  type        = string

  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft.Network/virtualNetworks/[^/]+$", var.hub_virtual_network_id))
    error_message = "hub_virtual_network_id must be a full virtual network resource ID."
  }
}

variable "firewall_private_ip" {
  description = "Private IP of the hub firewall. When set, a route table sends all outbound traffic (0.0.0.0/0) through it."
  type        = string
  default     = null

  validation {
    condition     = var.firewall_private_ip == null || can(cidrhost("${var.firewall_private_ip}/32", 0))
    error_message = "firewall_private_ip must be a valid IPv4 address."
  }
}

variable "private_dns_zone_ids" {
  description = "Private DNS zones (hosted in the hub) to link to this spoke so private endpoints resolve. Map of zone name to resource ID."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Tags applied to every resource in the module."
  type        = map(string)
}
