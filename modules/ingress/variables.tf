variable "names" {
  description = "Names from the naming module."
  type        = map(string)
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "App resource group."
  type        = string
}

variable "subnet_id" {
  description = "Dedicated Application Gateway subnet."
  type        = string
}

variable "backend" {
  description = "Where traffic goes. IaaS: empty fqdns (VM scale set joins the pool). PaaS: the web app's host name over HTTPS."
  type = object({
    protocol    = string
    port        = number
    fqdns       = list(string)
    health_path = optional(string, "/")
  })

  validation {
    condition     = contains(["Http", "Https"], var.backend.protocol)
    error_message = "backend.protocol must be Http or Https."
  }
}

variable "min_capacity" {
  description = "Minimum autoscale instances. 2 or more in prod for zone redundancy."
  type        = number
  default     = 1
}

variable "max_capacity" {
  description = "Maximum autoscale instances."
  type        = number
  default     = 3
}

variable "zones" {
  description = "Availability zones. Empty list = no zones."
  type        = list(string)
  default     = []
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives WAF and access logs."
  type        = string
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
}
