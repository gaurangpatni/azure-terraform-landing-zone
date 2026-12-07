variable "config_file" {
  description = "Generated platform settings (written by tools/lzconfig from the workbook)."
  type        = string
  default     = "../config/generated/platform.tfvars.json"
}

variable "github_repository" {
  description = "owner/name of the GitHub repository whose workflows may sign in."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "github_repository must look like owner/name."
  }
}

variable "github_environments" {
  description = "GitHub environments the deploy identity trusts. Each one can require a reviewer."
  type        = list(string)
  default     = ["platform", "dev", "test", "prod"]
}
