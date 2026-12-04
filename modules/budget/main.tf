# Monthly consumption budget with email alerts on actual and forecast spend.
# A budget does not stop spending; it tells people early.

locals {
  start_date = coalesce(var.start_date, formatdate("YYYY-MM-01'T'00:00:00Z", plantimestamp()))

  notifications = concat(
    [for t in var.actual_thresholds : { threshold = t, type = "Actual" }],
    var.forecast_threshold == null ? [] : [{ threshold = var.forecast_threshold, type = "Forecasted" }],
  )
}

resource "azurerm_consumption_budget_subscription" "this" {
  name            = var.name
  subscription_id = var.subscription_id
  amount          = var.amount
  time_grain      = "Monthly"

  time_period {
    start_date = local.start_date
  }

  dynamic "notification" {
    for_each = local.notifications

    content {
      enabled        = true
      threshold      = notification.value.threshold
      threshold_type = notification.value.type
      operator       = "GreaterThanOrEqualTo"
      contact_emails = var.contact_emails
    }
  }

  lifecycle {
    # The start date is fixed at first apply; later plans must not move it.
    ignore_changes = [time_period]
  }
}
