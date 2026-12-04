# network-hub

Hub VNet with a shared-services subnet (NSG attached), private DNS zones for private endpoints, and optional Azure Firewall and Azure Bastion behind `enable_firewall` / `enable_bastion` (both default `false` because they are billed per hour).

See `envs/` for how the module is called.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `names` | Name map from the naming module (`module.naming.names`). | `map(string)` | n/a | yes |
| `resource_group_name` | Resource group for the hub network. | `string` | n/a | yes |
| `location` | Azure region. | `string` | n/a | yes |
| `address_space` | Hub VNet address space. Must not overlap any spoke. | `list(string)` | n/a | yes |
| `shared_services_subnet_prefix` | Subnet for shared services and private endpoints (for example the platform Key Vault). | `string` | n/a | yes |
| `enable_firewall` | Deploy Azure Firewall (Standard). Off by default because it is billed per hour even when idle. | `bool` | `false` | no |
| `firewall_subnet_prefix` | Prefix for AzureFirewallSubnet. Azure requires /26 or larger. Used only when enable_firewall is true. | `string` | `null` | no |
| `enable_bastion` | Deploy Azure Bastion (Basic) for browser-based VM access without public IPs on VMs. Off by default for cost. | `bool` | `false` | no |
| `bastion_subnet_prefix` | Prefix for AzureBastionSubnet. Azure requires /26 or larger. Used only when enable_bastion is true. | `string` | `null` | no |
| `private_dns_zones` | Private DNS zones hosted in the hub and linked to it. Spokes link to the same zones. | `set(string)` | `["privatelink.vaultcore.azure.net"]` | no |
| `log_analytics_workspace_id` | Workspace for firewall diagnostic logs. Required when enable_firewall is true. | `string` | `null` | no |
| `tags` | Tags applied to every resource in the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
|---|---|
| `virtual_network_id` | Hub VNet resource ID. Spokes use it for peering. |
| `virtual_network_name` | Hub VNet name. |
| `shared_services_subnet_id` | Subnet ID for shared private endpoints. |
| `private_dns_zone_ids` | Map of private DNS zone name to resource ID. |
| `firewall_private_ip` | Private IP of Azure Firewall, or null when the firewall is disabled. Spokes route 0.0.0.0/0 here. |

## Tests

`tests/network_hub.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/network-hub
terraform init -backend=false
terraform test
```
