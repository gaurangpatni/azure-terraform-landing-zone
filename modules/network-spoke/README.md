# network-spoke

Spoke VNet with one NSG per subnet, VNet peering to the hub in both directions, private DNS zone links, and an optional route table that sends `0.0.0.0/0` to the hub firewall.

See `envs/` for how the module is called.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `names` | Name map from the naming module (`module.naming.names`). | `map(string)` | n/a | yes |
| `resource_group_name` | Resource group for the spoke network. | `string` | n/a | yes |
| `location` | Azure region. | `string` | n/a | yes |
| `address_space` | Spoke VNet address space. Must not overlap the hub or other spokes. | `list(string)` | n/a | yes |
| `subnets` | Subnets to create. Key is the short subnet name (used as snet-<key>). Set private_endpoints = true on the subnet that holds private endpoints. | `map(object({ address_prefix = string, private_endpoints = optional(bool, false) }))` | n/a | yes |
| `hub_virtual_network_id` | Resource ID of the hub VNet to peer with. | `string` | n/a | yes |
| `firewall_private_ip` | Private IP of the hub firewall. When set, a route table sends all outbound traffic (0.0.0.0/0) through it. | `string` | `null` | no |
| `private_dns_zone_ids` | Private DNS zones (hosted in the hub) to link to this spoke so private endpoints resolve. Map of zone name to resource ID. | `map(string)` | `{}` | no |
| `tags` | Tags applied to every resource in the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
|---|---|
| `virtual_network_id` | Spoke VNet resource ID. |
| `virtual_network_name` | Spoke VNet name. |
| `subnet_ids` | Map of subnet key to subnet resource ID. |
| `private_endpoint_subnet_id` | ID of the first subnet marked private_endpoints = true, or null if none. |

## Tests

`tests/network_spoke.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/network-spoke
terraform init -backend=false
terraform test
```
