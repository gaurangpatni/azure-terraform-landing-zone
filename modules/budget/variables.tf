variable "name" {
  description = "Budget name."
  type        = string
}

variable "subscription_id" {
  description = "Subscription resource ID (`/subscriptions/<guid>`) the budget watches."
  type        = string

  validation {
    condition     = can(regex("^/subscriptions/[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "subscription_id must look like /subscriptions/<guid>."
  }
}

variable "amount" {
  description = "Monthly budget in the billing currency of the subscription."
  type        = number

  validation {
    condition     = var.amount > 0
    error_message = "amount must be greater than 0."
  }
}

variable "start_date" {
  description = "First month of the budget, RFC 3339 on the first day of a month, for example 2027-01-01T00:00:00Z. Null uses the current month at first apply."
  type        = string
  default     = null

  validation {
    condition     = var.start_date == null || can(regex("^[0-9]{4}-[0-9]{2}-01T00:00:00Z$", var.start_date))
    error_message = "start_date must be the first day of a month, for example 2027-01-01T00:00:00Z."
  }
}

variable "actual_thresholds" {
  description = "Percentages of the budget that trigger an alert on actual spend."
  type        = list(number)
  default     = [50, 80, 100]

  validation {
    condition     = length(var.actual_thresholds) > 0 && alltrue([for t in var.actual_thresholds : t > 0 && t <= 1000])
    error_message = "actual_thresholds must contain values between 1 and 1000."
  }
}

variable "forecast_threshold" {
  description = "Percentage of the budget that triggers an alert on forecast spend. Null disables the forecast alert."
  type        = number
  default     = 100
}

variable "contact_emails" {
  description = "Email addresses that receive budget alerts."
  type        = list(string)

  validation {
    condition     = length(var.contact_emails) > 0 && alltrue([for e in var.contact_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "contact_emails must contain at least one valid email address."
  }
}
