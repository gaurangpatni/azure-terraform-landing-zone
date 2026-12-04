# budget

Monthly consumption budget for the subscription with email alerts on actual spend (default 50/80/100 %) and on forecast spend (default 100 %).

See `envs/` for how the module is called.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `name` | Budget name. | `string` | n/a | yes |
| `subscription_id` | Subscription resource ID (`/subscriptions/<guid>`) the budget watches. | `string` | n/a | yes |
| `amount` | Monthly budget in the billing currency of the subscription. | `number` | n/a | yes |
| `start_date` | First month of the budget, RFC 3339 on the first day of a month, for example 2027-01-01T00:00:00Z. Null uses the current month at first apply. | `string` | `null` | no |
| `actual_thresholds` | Percentages of the budget that trigger an alert on actual spend. | `list(number)` | `[50, 80, 100]` | no |
| `forecast_threshold` | Percentage of the budget that triggers an alert on forecast spend. Null disables the forecast alert. | `number` | `100` | no |
| `contact_emails` | Email addresses that receive budget alerts. | `list(string)` | n/a | yes |

## Outputs

| Name | Description |
|---|---|
| `id` | Budget resource ID. |
| `notification_count` | Number of alert rules on the budget. |

## Tests

`tests/budget.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/budget
terraform init -backend=false
terraform test
```
