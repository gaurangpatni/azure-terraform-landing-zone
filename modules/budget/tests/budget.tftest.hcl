# Unit tests with a mocked azurerm provider: no Azure login needed.

mock_provider "azurerm" {}

variables {
  name            = "budget-lz-platform-eus2"
  subscription_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
  amount          = 150
  start_date      = "2027-01-01T00:00:00Z"
  contact_emails  = ["platform-team@example.com"]
}

run "actual_and_forecast_alerts" {
  command = plan

  assert {
    condition     = output.notification_count == 4
    error_message = "Expected 3 actual alerts and 1 forecast alert by default."
  }

  assert {
    condition     = azurerm_consumption_budget_subscription.this.time_grain == "Monthly"
    error_message = "Budget must reset monthly."
  }
}

run "forecast_alert_optional" {
  command = plan

  variables {
    forecast_threshold = null
  }

  assert {
    condition     = output.notification_count == 3
    error_message = "Forecast alert should be removable."
  }
}

run "default_start_date_is_first_of_month" {
  command = plan

  variables {
    start_date = null
  }

  assert {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-01T00:00:00Z$", one(azurerm_consumption_budget_subscription.this.time_period).start_date))
    error_message = "Computed start date must be the first day of the current month."
  }
}

run "rejects_mid_month_start" {
  command = plan

  variables {
    start_date = "2027-01-15T00:00:00Z"
  }

  expect_failures = [var.start_date]
}

run "rejects_zero_amount" {
  command = plan

  variables {
    amount = 0
  }

  expect_failures = [var.amount]
}

run "rejects_bad_email" {
  command = plan

  variables {
    contact_emails = ["not-an-email"]
  }

  expect_failures = [var.contact_emails]
}
