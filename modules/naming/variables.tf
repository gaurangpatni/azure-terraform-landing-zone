variable "workload" {
  description = "Short workload or platform name used in every resource name, for example `lz` or `cases`."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,9}$", var.workload))
    error_message = "workload must be 2-10 lowercase letters or digits and start with a letter."
  }
}

variable "environment" {
  description = "Deployment stage. `platform` holds shared connectivity and management resources."
  type        = string

  validation {
    condition     = contains(["platform", "dev", "prod"], var.environment)
    error_message = "environment must be one of: platform, dev, prod."
  }
}

variable "location" {
  description = "Azure region name, for example `eastus2`. Must be a key of the region short-code map in this module."
  type        = string

  validation {
    condition     = contains(["eastus2", "centralus", "westeurope", "germanywestcentral", "centralindia"], var.location)
    error_message = "location is not in the supported region list. Add it to local.region_codes first."
  }
}

variable "instance" {
  description = "Three-digit instance number, used when more than one copy of a resource exists in the same scope."
  type        = string
  default     = "001"

  validation {
    condition     = can(regex("^[0-9]{3}$", var.instance))
    error_message = "instance must be exactly three digits, for example 001."
  }
}

variable "unique_seed" {
  description = "Any stable string (normally the subscription ID). Hashed into a 4-character suffix for globally unique names such as Key Vault."
  type        = string
  default     = ""
}

variable "owner" {
  description = "Team or person accountable for the resources. Stored in the mandatory `owner` tag."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "cost_centre" {
  description = "Finance cost-centre code. Stored in the mandatory `cost-centre` tag."
  type        = string

  validation {
    condition     = can(regex("^[A-Z0-9-]{2,20}$", var.cost_centre))
    error_message = "cost_centre must be 2-20 characters of upper-case letters, digits or hyphens, for example CC-1042."
  }
}

variable "data_classification" {
  description = "Highest data classification stored in these resources. Stored in the mandatory `data-classification` tag."
  type        = string

  validation {
    condition     = contains(["public", "internal", "confidential", "restricted"], var.data_classification)
    error_message = "data_classification must be one of: public, internal, confidential, restricted."
  }
}

variable "extra_tags" {
  description = "Optional extra tags. They cannot overwrite the mandatory tags."
  type        = map(string)
  default     = {}
}
