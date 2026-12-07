variable "names" {
  description = "Names from the naming module."
  type        = map(string)
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_id" {
  description = "App resource group ID."
  type        = string
}

variable "resource_group_name" {
  description = "App resource group name."
  type        = string
}

variable "address_space" {
  description = "Spoke range from the IPAM lock file."
  type        = string
}

variable "subnets" {
  description = "Subnet role => settings, from the generated tfvars."
  type = map(object({
    address_prefix    = string
    delegation        = optional(string)
    route_to_firewall = bool
  }))

  validation {
    condition     = alltrue([for k in keys(var.subnets) : contains(["web", "app", "data", "appgw", "integration", "functions"], k)])
    error_message = "Unknown subnet role. Allowed: web, app, data, appgw, integration, functions."
  }
}

variable "public_ingress" {
  description = "True when the app is published through Application Gateway WAF."
  type        = bool
}

variable "hub_virtual_network_id" {
  description = "Hub VNet to peer with."
  type        = string
}

variable "hub_address_space" {
  description = "Hub range. Allowed to reach admin ports (Bastion) and the data tier."
  type        = string
}

variable "firewall_private_ip" {
  description = "Hub firewall IP for the default route. Null = no route table (trial profile)."
  type        = string
  default     = null
}

variable "private_dns_zone_ids" {
  description = "Key => ID of a hub private DNS zone to link this spoke to."
  type        = map(string)
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives diagnostic logs."
  type        = string
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
}
