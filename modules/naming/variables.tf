variable "org_prefix" {
  description = "2-5 lowercase letters that start every name, from the Platform sheet."
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2,5}$", var.org_prefix))
    error_message = "org_prefix must be 2-5 lowercase letters."
  }
}

variable "app" {
  description = "App name from the Apps sheet, or `hub` for the platform."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,11}$", var.app))
    error_message = "app must be 2-12 lowercase letters or digits and start with a letter."
  }
}

variable "environment" {
  description = "dev, test, prod, or platform for shared resources."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod", "platform"], var.environment)
    error_message = "environment must be dev, test, prod or platform."
  }
}

variable "location" {
  description = "Azure region, for example eastus2."
  type        = string

  validation {
    condition     = contains(["eastus2", "centralus", "westeurope", "northeurope", "uksouth", "centralindia", "southeastasia", "australiaeast"], var.location)
    error_message = "location is not supported. Add it to region_codes here and REGIONS in tools/lzconfig/rules.py."
  }
}

variable "subscription_id" {
  description = "Subscription the resources live in. Hashed into globally unique names."
  type        = string
}
