variable "app_name" {
  description = "App name, shown on the placeholder page."
  type        = string
}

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

variable "subnet_ids" {
  description = "Subnet role => ID. Needs web and app."
  type        = map(string)
}

variable "size" {
  description = "small, medium or large."
  type        = string
}

variable "instance_count" {
  description = "VMs per tier."
  type        = number
}

variable "zones" {
  description = "Availability zones to spread VMs over. Empty list = no zones."
  type        = list(string)
  default     = []
}

variable "public_ingress" {
  description = "True when the web tier sits behind Application Gateway instead of an internal load balancer."
  type        = bool
}

variable "app_gateway_backend_pool_id" {
  description = "Application Gateway backend pool the web VMs join. Required when public_ingress is true."
  type        = string
  default     = null
}

variable "ssh_public_key" {
  description = "Break-glass SSH public key (people sign in with Entra ID). Comes from a pipeline variable, never from Excel."
  type        = string

  validation {
    condition     = can(regex("^(ssh-rsa|ssh-ed25519) ", var.ssh_public_key))
    error_message = "ssh_public_key must be an RSA or Ed25519 OpenSSH public key (the types Azure accepts)."
  }
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
}
