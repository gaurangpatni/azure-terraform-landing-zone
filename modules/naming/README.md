# naming

Computes resource names and the mandatory tag set. Creates no Azure resources, so its tests need no provider at all.

## Usage

```hcl
module "naming" {
  source = "../../modules/naming"

  workload            = "lz"
  environment         = "dev"
  location            = "eastus2"
  unique_seed         = data.azurerm_subscription.current.subscription_id
  owner               = "app-team"
  cost_centre         = "CC-1042"
  data_classification = "internal"
}

# module.naming.names.virtual_network -> "vnet-lz-dev-eus2-001"
# module.naming.tags                   -> owner, environment, cost-centre, data-classification, workload, managed-by
```

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `workload` | Short workload or platform name used in every resource name, for example `lz` or `cases`. | `string` | n/a | yes |
| `environment` | Deployment stage. `platform` holds shared connectivity and management resources. | `string` | n/a | yes |
| `location` | Azure region name, for example `eastus2`. Must be a key of the region short-code map in this module. | `string` | n/a | yes |
| `instance` | Three-digit instance number, used when more than one copy of a resource exists in the same scope. | `string` | `"001"` | no |
| `unique_seed` | Any stable string (normally the subscription ID). Hashed into a 4-character suffix for globally unique names such as Key Vault. | `string` | `""` | no |
| `owner` | Team or person accountable for the resources. Stored in the mandatory `owner` tag. | `string` | n/a | yes |
| `cost_centre` | Finance cost-centre code. Stored in the mandatory `cost-centre` tag. | `string` | n/a | yes |
| `data_classification` | Highest data classification stored in these resources. Stored in the mandatory `data-classification` tag. | `string` | n/a | yes |
| `extra_tags` | Optional extra tags. They cannot overwrite the mandatory tags. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|---|---|
| `names` | Map of resource names that follow the landing zone convention. |
| `tags` | Mandatory tags merged with any extra tags. Apply to every resource. |
| `region_code` | Short region code used in names, for example `eus2`. |
| `mandatory_tag_keys` | The four business tag keys that Azure Policy requires on every resource group. |

## Tests

`tests/naming.tftest.hcl` runs with `terraform test` and a mocked `azurerm` provider (no Azure login).

```bash
cd modules/naming
terraform init -backend=false
terraform test
```
