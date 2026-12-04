# log-analytics

Central Log Analytics workspace (shared-key access off) and the subscription Activity Log export. Other modules follow the same diagnostic-settings pattern to send their logs here.

See `envs/` for how the module is called.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `name` | Log Analytics workspace name. | `string` | n/a | yes |
| `resource_group_name` | Resource group that holds the workspace. | `string` | n/a | yes |
| `location` | Azure region. | `string` | n/a | yes |
| `retention_in_days` | How long logs are kept in the interactive tier. 30 days is included in the ingestion price. | `number` | `30` | no |
| `daily_quota_gb` | Daily ingestion cap in GB. -1 means no cap. A cap protects the budget from a noisy resource. | `number` | `"${-1}"` | no |
| `export_activity_log` | Send the subscription Activity Log (who changed what) to this workspace. | `bool` | `true` | no |
| `subscription_id` | Subscription resource ID (`/subscriptions/<guid>`). Required when export_activity_log is true. | `string` | `null` | no |
| `tags` | Tags applied to the workspace. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
|---|---|
| `id` | Resource ID of the workspace. Pass this to diagnostic settings in other modules. |
| `name` | Workspace name. |
| `workspace_id` | Workspace (customer) ID, used by agents and some queries. |

## Tests

`tests/log_analytics.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/log-analytics
terraform init -backend=false
terraform test
```
