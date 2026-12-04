# key-vault

Key Vault in Azure RBAC mode with purge protection, public network access off, network ACL default `Deny`, an optional private endpoint, and audit logs sent to Log Analytics.

See `envs/` for how the module is called.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `name` | Key Vault name. Globally unique, 3-24 characters. | `string` | n/a | yes |
| `resource_group_name` | Resource group for the vault. | `string` | n/a | yes |
| `location` | Azure region. | `string` | n/a | yes |
| `sku_name` | standard or premium (premium adds HSM-backed keys). | `string` | `"standard"` | no |
| `soft_delete_retention_days` | Days a deleted vault or secret can be recovered. Cannot be changed after creation. | `number` | `90` | no |
| `public_network_access_enabled` | Allow access over the public endpoint. Off by default: use the private endpoint. | `bool` | `false` | no |
| `allowed_ip_ranges` | Public IP ranges allowed through the firewall when public access is enabled, for example a build agent. | `list(string)` | `[]` | no |
| `private_endpoint` | Create a private endpoint in this subnet and register it in this private DNS zone. Null skips it. | `object({ subnet_id = string, private_dns_zone_id = string, name = string })` | `null` | no |
| `enable_diagnostics` | Send audit logs and metrics to log_analytics_workspace_id. | `bool` | `true` | no |
| `log_analytics_workspace_id` | Workspace for Key Vault audit logs. Required when enable_diagnostics is true. | `string` | `null` | no |
| `tags` | Tags applied to every resource in the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
|---|---|
| `id` | Key Vault resource ID. Use it as the scope for role assignments. |
| `name` | Key Vault name. |
| `vault_uri` | Vault URI, for example https://kv-lz-prd-1a2b.vault.azure.net/. |
| `private_endpoint_ip` | Private IP of the vault's private endpoint, or null. |

## Tests

`tests/key_vault.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/key-vault
terraform init -backend=false
terraform test
```
