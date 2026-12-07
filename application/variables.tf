# Every variable except ssh_public_key is written by tools/lzconfig into
# config/generated/apps/<app>-<env>.tfvars.json. Change the Excel workbook,
# not this file.

variable "platform" {
  description = "Shared settings from the Platform sheet."
  type = object({
    org_prefix         = string
    location           = string
    cost_profile       = string
    subscription_id    = string
    log_retention_days = number
  })
}

variable "app" {
  description = "One row of the Apps sheet."
  type = object({
    name                  = string
    environment           = string
    pattern               = string
    database              = string
    public_ingress        = string
    compute_size          = string
    instance_count        = number
    criticality           = string
    subscription_id       = string
    admin_group_object_id = string
    budget_monthly        = number
    alert_email           = string
  })

  validation {
    condition     = contains(["iaas", "paas", "serverless"], var.app.pattern)
    error_message = "app.pattern must be iaas, paas or serverless."
  }

  validation {
    condition     = contains(["sqlserver", "postgresql", "cosmosdb", "none"], var.app.database)
    error_message = "app.database must be sqlserver, postgresql, cosmosdb or none."
  }
}

variable "network" {
  description = "Spoke range and subnets from the IPAM lock file."
  type = object({
    address_space = string
    subnets = map(object({
      address_prefix    = string
      delegation        = optional(string)
      route_to_firewall = bool
    }))
  })
}

variable "private_dns_zones" {
  description = "Key => private DNS zone name this app needs."
  type        = map(string)
}

variable "tags" {
  description = "Owner, cost-centre, environment and data-classification tags."
  type        = map(string)

  validation {
    condition     = alltrue([for t in ["owner", "cost-centre", "environment", "data-classification"] : contains(keys(var.tags), t)])
    error_message = "tags must include owner, cost-centre, environment and data-classification."
  }
}

variable "ssh_public_key" {
  description = "Break-glass SSH public key for IaaS apps. Set as the pipeline variable TF_VAR_ssh_public_key; never in Excel."
  type        = string
  default     = null
}
