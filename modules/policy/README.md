# policy

Azure Policy assignments at subscription scope, using built-in definitions only: allowed locations (resources and resource groups), required tags on resource groups, no public IPs on network interfaces, and Key Vault deletion protection. `enforce = false` switches all of them to report-only.

See `envs/` for how the module is called.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `subscription_id` | Subscription resource ID (`/subscriptions/<guid>`) where the policies are assigned. | `string` | n/a | yes |
| `name_prefix` | Prefix for assignment names, for example `pa-lz-platform`. | `string` | n/a | yes |
| `allowed_locations` | Regions where resources and resource groups may be created. | `list(string)` | n/a | yes |
| `required_tags` | Tag keys every resource group must carry. One assignment is created per tag. | `set(string)` | `["owner", "environment", "cost-centre", "data-classification"]` | no |
| `deny_public_ip_on_nic` | Block network interfaces with a public IP. Inbound access should go through Bastion or a load balancer. | `bool` | `true` | no |
| `key_vault_deletion_protection_effect` | Effect for the Key Vault deletion protection policy: Audit, Deny or Disabled. | `string` | `"Deny"` | no |
| `enforce` | true blocks non-compliant changes. false reports them only (DoNotEnforce), useful when rolling out to an existing subscription. | `bool` | `true` | no |

## Outputs

| Name | Description |
|---|---|
| `assignment_ids` | Map of assignment name to assignment resource ID. |

## Tests

`tests/policy.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/policy
terraform init -backend=false
terraform test
```
