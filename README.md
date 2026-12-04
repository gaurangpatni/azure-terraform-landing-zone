# Azure Terraform Landing Zone

Reusable Terraform modules that build the same secure Azure network, secrets and logging foundation for every environment, checked on every pull request.

[![terraform](https://github.com/gaurangpatni/azure-terraform-landing-zone/actions/workflows/terraform.yml/badge.svg)](https://github.com/gaurangpatni/azure-terraform-landing-zone/actions/workflows/terraform.yml)
![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.9-7B42BC)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

> Designed for Azure; infrastructure validated in CI; deployment runbook included.

## Business case

**Scenario:** a US legal-services company runs a case-management and settlement-payments platform on Azure. Three teams create their own environments in the Azure portal when they need one. Finance and client data pass through these environments, and the company is audited every year.

**The problem.** Teams build Azure environments by hand and each one ends up different. Address ranges overlap, some Key Vaults are open to the internet, tags are missing, and nobody can show who changed what.

**Why it costs the business**

- **Slower releases.** A fix tested in one environment is not proof it works in another, so releases wait for manual checks.
- **Audit findings.** No change history and no consistent controls means findings and extra evidence requests at every audit.
- **Security exposure.** Public endpoints and missing purge protection are found late, often by someone outside the team.
- **Cost leakage.** Untagged resources have no owner and no cost centre, so nobody switches them off.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/current-state-dark.svg">
  <img src="docs/images/current-state-light.svg" alt="Current state: three teams build environments by hand in the Azure portal. Each environment differs: overlapping VNets, a Key Vault open to the internet, missing tags, a VM with a public IP, and changes that are not recorded." width="100%">
</picture>

## Solution

Every environment is built from the same Terraform modules, and every change goes through a pull request.

- **One definition, many environments.** dev and prod call the same modules. Only sizes and address ranges differ, and they sit side by side in code.
- **Checks before merge.** Format, validation, unit tests, linting and a security scan run on every pull request. A plan is posted to the PR when Azure access is configured.
- **Guardrails after merge.** Azure Policy denies resources in other regions, resource groups without the four business tags, public IPs on network interfaces, and Key Vaults without deletion protection, whoever creates them.
- **No stored cloud credentials.** GitHub Actions signs in to Azure with OIDC. There is no client secret to leak or rotate.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/solution-dark.svg">
  <img src="docs/images/solution-light.svg" alt="Solution flow: engineer, pull request, automated checks (fmt, validate, test, TFLint, Checkov, plan), review, merge, then a manual deploy workflow applies the same modules to dev and to prod, with a reviewer gate for prod." width="100%">
</picture>

## Architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/architecture-dark.svg">
  <img src="docs/images/architecture-light.svg" alt="Architecture: GitHub Actions signs in to Microsoft Entra ID with OIDC. Terraform state lives in an Azure Storage account. In the subscription, Azure Policy and a budget apply to everything. A hub VNet holds shared services (platform Key Vault private endpoint, private DNS zone, optional Azure Firewall and Bastion). Dev and prod spoke VNets peer with the hub and each have their own Key Vault with a private endpoint. Logs go to Log Analytics." width="100%">
</picture>

| Part | What it is | Code |
|---|---|---|
| Hub VNet `10.0.0.0/22` | Shared services subnet with NSG, private DNS zone for Key Vault, optional Azure Firewall and Bastion | `modules/network-hub`, `envs/platform` |
| Spoke VNets | dev `10.10.0.0/22`, prod `10.20.0.0/20`; NSG per subnet; peered to the hub in both directions | `modules/network-spoke`, `envs/dev`, `envs/prod` |
| Key Vault (×3) | RBAC mode, purge protection, public access off, private endpoint, audit logs to Log Analytics | `modules/key-vault` |
| Log Analytics | Central workspace, Activity Log export, shared-key query access off | `modules/log-analytics` |
| Azure Policy | Built-in definitions at subscription scope | `modules/policy` |
| Budget | Monthly budget with actual and forecast alerts | `modules/budget` |
| State | Azure Storage, Entra ID auth, versioning, blob-lease locking, one key per root | `envs/*/backend.tf`, [RUNBOOK step 4](docs/RUNBOOK.md#step-4-create-the-terraform-state-storage) |
| CI identity | Entra ID app with federated credentials; separate read (plan) and write (deploy) apps | `.github/workflows/`, [RUNBOOK step 9](docs/RUNBOOK.md#step-9-create-the-github-oidc-identities) |

**Key decisions**

- **Hub-and-spoke, not Virtual WAN.** One region and two spokes; a hub VNet costs nothing idle and keeps routing visible in code ([ADR 0001](docs/adr/0001-hub-and-spoke-vnets.md)).
- **dev and prod cannot reach each other.** Peering is not transitive. Spoke-to-spoke traffic only flows if someone enables the firewall and adds a rule.
- **Firewall and Bastion are off by default.** Both are billed per hour while they exist. One variable turns each on (`enable_firewall`, `enable_bastion`).
- **Three state files.** `platform`, `dev` and `prod` are separate roots with separate state, so a mistake in dev cannot change prod state ([ADR 0005](docs/adr/0005-remote-state-azure-storage.md)).

## Tech stack

| Area | Tools |
|---|---|
| Infrastructure as code | Terraform `>= 1.9` (CI pins 1.17.3), `hashicorp/azurerm` `~> 4.81` |
| Cloud | Azure: Virtual Network, VNet peering, NSG, Private Endpoint, Private DNS, Key Vault, Log Analytics, Azure Monitor diagnostic settings, Azure Policy, Cost Management budgets, Storage |
| CI/CD | GitHub Actions, OIDC workload identity federation, GitHub environments with required reviewers |
| Quality and security | `terraform fmt`, `terraform validate`, `terraform test` with `mock_provider`, TFLint 0.66 + azurerm ruleset 0.33, Checkov 3.4.14, actionlint |
| Docs | Architecture decision records, runbook, SVG diagrams generated by Python |

## Features demonstrated

- **Reusable modules, one per concern** with typed variables, descriptions, `validation` blocks and outputs: [`modules/`](modules/).
- **Naming convention and mandatory tags in one place.** `modules/naming` returns names like `vnet-lz-prod-eus2-001` and the `owner`, `environment`, `cost-centre`, `data-classification` tags. Extra tags cannot overwrite them.
- **45 unit tests that need no Azure account.** Each module has `tests/*.tftest.hcl` using `mock_provider "azurerm"`; they check naming, tag merging, CIDR and name validation, cost flags, peering wiring and policy parameters.
- **Input validation that fails early.** Invalid CIDR blocks, firewall subnets smaller than `/26`, Key Vault names over 24 characters, budget start dates not on the 1st, and wrong policy effects are rejected at plan time.
- **Secure Key Vault defaults:** `rbac_authorization_enabled = true`, `purge_protection_enabled = true`, `public_network_access_enabled = false`, network ACL `Deny`, private endpoint, audit logs ([`modules/key-vault/main.tf`](modules/key-vault/main.tf)).
- **Diagnostic-settings pattern.** Key Vault, firewall and the subscription Activity Log all send logs to one workspace with `azurerm_monitor_diagnostic_setting`.
- **Policy as code with built-ins only**, each assignment commented with the built-in's name and effect ([`modules/policy/main.tf`](modules/policy/main.tf)).
- **Cost controls:** firewall and Bastion behind flags that default to `false`; consumption budget with forecast alert; Log Analytics retention of 30 days by default.
- **Checkov passes with one documented skip** (`CKV_AZURE_216` on the firewall, because threat intelligence is set on the attached firewall policy).
- **Passwordless CI:** `id-token: write` only on jobs that log in; separate read and write identities; plan job skipped, not failed, when Azure is not configured.
- **Manual, approval-gated deploys:** `deploy.yml` uploads the plan, waits for a reviewer on the GitHub environment, then applies that exact plan file.
- **Reproducible diagrams:** [`docs/diagrams/build_diagrams.py`](docs/diagrams/build_diagrams.py) generates all SVGs; no binary assets.

## CI/CD pipeline

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pipeline-dark.svg">
  <img src="docs/images/pipeline-light.svg" alt="Pipeline: pull_request, push to main and workflow_dispatch trigger five parallel jobs (fmt, validate, test, tflint, checkov). When all pass, the plan job runs only if Azure OIDC is configured. deploy.yml is manual: choose root, plan, approval, apply." width="100%">
</picture>

| Job | What it checks | Why it matters | File |
|---|---|---|---|
| Format | `terraform fmt -check -recursive` | Consistent style keeps diffs small and reviews about content | [`terraform.yml`](.github/workflows/terraform.yml) |
| Validate (×10) | `init -backend=false` + `validate` for every module and env | Catches syntax errors, wrong argument names and type errors without Azure | [`terraform.yml`](.github/workflows/terraform.yml) |
| Test (×7) | `terraform test` with a mocked provider, per module | Proves module logic (names, tags, flags, validation) on every change | `modules/*/tests/` |
| TFLint | Terraform rules (preset `all`) + azurerm ruleset | Finds unused declarations, missing docs and invalid Azure values that `validate` misses | [`.tflint.hcl`](.tflint.hcl) |
| Checkov | Security and compliance scan, pinned version | Blocks public endpoints, missing NSGs, weak Key Vault settings before merge | [`terraform.yml`](.github/workflows/terraform.yml) |
| Plan (×3) | OIDC login, `init` with remote state, `plan`, PR comment | Reviewers see exactly what will change. **Runs only when `vars.AZURE_CLIENT_ID` is set; skipped otherwise, so the workflow stays green without Azure** | [`terraform.yml`](.github/workflows/terraform.yml) |
| Deploy (manual) | Plan, GitHub environment approval, apply the saved plan | Nothing reaches Azure without a person starting it, and prod needs a reviewer | [`deploy.yml`](.github/workflows/deploy.yml) |

Workflow defaults: `permissions: contents: read`, one run per branch with older PR runs cancelled, action versions pinned to major tags, tool versions pinned.

<details>
<summary><strong>Security, governance and other considerations</strong> (by Well-Architected pillar)</summary>

### Security

- No secrets in the repository or in GitHub secrets. CI uses OIDC; identifiers are stored as repository variables.
- Read and write are separate identities. The plan app has Reader plus state access; the deploy app has Contributor and Resource Policy Contributor and can only be used inside a GitHub environment.
- Key Vaults: Azure RBAC, purge protection, no public network access, private endpoint, audit logs.
- NSG on every subnet, including the Bastion subnet with the rules Azure requires.
- Azure Policy denies public IPs on network interfaces and Key Vaults without deletion protection.
- Checkov in CI; Azure Policy in the subscription. One checks code, the other checks reality.
- Terraform state: Entra ID auth only (shared keys disabled), no public blob access, TLS 1.2.

### Reliability

- Remote state with blob-lease locking, versioning and soft delete; one state file per root.
- Firewall and its public IP are zone-redundant (zones 1-3) when enabled; state storage is ZRS.
- Key Vault soft delete: 90 days in platform and prod, 7 in dev.
- `prevent_deletion_if_contains_resources` stops Terraform deleting a resource group that holds resources it does not manage.
- `deploy.yml` never runs two deployments of the same root at once (concurrency group).

### Cost optimization

- Hourly-billed services (Azure Firewall, Azure Bastion) are off by default.
- Subscription budget with alerts at 50, 80 and 100 % of actual spend and 100 % of forecast.
- Mandatory `cost-centre` and `owner` tags, enforced on resource groups by policy, so every cost has an owner.
- Log Analytics keeps 30 days (included in ingestion pricing); `daily_quota_gb` can cap ingestion.
- dev uses smaller address ranges and the same SKUs; nothing in dev is sized for production load.

### Operational excellence

- Every change goes through a pull request with a template and checklist.
- Module READMEs list every input and output; ADRs record why decisions were made.
- One naming convention for all resources, so resources can be found and queried by pattern.
- A step-by-step runbook covers bootstrap, deploy, verify, promote and teardown.

### Performance efficiency

- Address plan leaves room to grow: more than half of the prod `/20` is unassigned, and the dev `/22` has room for another `/24`.
- Private endpoints keep Key Vault traffic on the Microsoft backbone instead of the internet.
- No component in the path adds latency by default; the firewall is optional and only added when egress filtering is needed.

</details>

<details>
<summary><strong>Design decisions</strong></summary>

| # | Decision | Main reason |
|---|---|---|
| [0001](docs/adr/0001-hub-and-spoke-vnets.md) | Hub-and-spoke VNets, not Virtual WAN | One region, two spokes; no hourly hub cost; routing visible in code |
| [0002](docs/adr/0002-github-oidc-instead-of-secrets.md) | GitHub OIDC, not client secrets | Nothing to rotate or leak; tokens bound to repo, branch, PR or environment |
| [0003](docs/adr/0003-one-module-per-concern.md) | One module per concern, thin env roots | dev and prod run identical code; modules are testable in isolation |
| [0004](docs/adr/0004-built-in-azure-policy.md) | Built-in Azure Policy definitions at subscription scope | Maintained by Microsoft, understood by auditors, applies to every caller |
| [0005](docs/adr/0005-remote-state-azure-storage.md) | Remote state in Azure Storage, one key per root | Locking, recovery, small blast radius, no storage keys |

</details>

<details>
<summary><strong>Project structure</strong></summary>

```text
.
├── .github/
│   ├── workflows/terraform.yml    # PR and main checks; plan when Azure OIDC is configured
│   ├── workflows/deploy.yml       # manual plan → approval → apply
│   └── pull_request_template.md   # checklist for every change
├── modules/                       # reusable modules, each with README and tests/
│   ├── naming/                    # names and mandatory tags; no resources
│   ├── network-hub/               # hub VNet, shared subnet, private DNS, optional firewall/Bastion
│   ├── network-spoke/             # spoke VNet, NSGs, peering both ways, optional route to firewall
│   ├── key-vault/                 # RBAC Key Vault, private endpoint, diagnostics
│   ├── log-analytics/             # workspace and Activity Log export
│   ├── policy/                    # built-in Azure Policy assignments
│   └── budget/                    # consumption budget and alerts
├── envs/
│   ├── platform/                  # hub, logs, platform Key Vault, policy, budget (apply first)
│   ├── dev/                       # dev spoke and Key Vault
│   └── prod/                      # prod spoke and Key Vault (larger ranges, longer retention)
├── docs/
│   ├── RUNBOOK.md                 # deploy from scratch in Azure Cloud Shell
│   ├── adr/                       # architecture decision records
│   ├── diagrams/build_diagrams.py # generates the SVGs
│   └── images/                    # animated SVG diagrams, dark and light
├── .tflint.hcl                    # TFLint rules
├── .editorconfig
└── CONTRIBUTING.md                # local checks and conventions
```

</details>

<details>
<summary><strong>Deploy it yourself</strong></summary>

The full guide is [docs/RUNBOOK.md](docs/RUNBOOK.md). It uses Azure Cloud Shell, so nothing needs to be installed locally. Short version, after creating the state storage account (runbook step 4):

```bash
cd envs/platform && cp terraform.tfvars.example terraform.tfvars   # fill in owner, cost_centre, emails
terraform init -backend-config="resource_group_name=<rg>" -backend-config="storage_account_name=<account>" \
  -backend-config="container_name=tfstate" -backend-config="key=platform.tfstate"
terraform plan -out=tfplan && terraform apply tfplan
cd ../dev && cp terraform.tfvars.example terraform.tfvars          # then the same init (key=dev.tfstate), plan, apply
```

This creates billed resources. Read the cost warning in the runbook and run the teardown step when you are done.

</details>

<details>
<summary><strong>Limitations and next steps</strong></summary>

**Limitations**

- **Not deployed by this repository's CI.** CI proves the code is well-formed, tested and scanned. The plan job and `deploy.yml` are written and lint-clean but only run once Azure OIDC variables are set (runbook steps 9-10).
- **The runbook has not been executed by CI.** Commands follow current `az`, `terraform` and `gh` syntax; report anything that has changed.
- **Single subscription.** platform, dev and prod share one subscription, separated by resource groups and VNets. Real separation would use one subscription per environment under a management group.
- **Firewall off by default.** Without it there is no central egress filtering or inspection of outbound traffic.
- **GitHub-hosted runners are outside the VNet.** Key Vault public access is disabled, so anything that needs the vault's data plane (secrets, keys) cannot run from a hosted runner.
- **azurerm 4.x.** The code targets the last 4.x line (`~> 4.81`). azurerm 5.0 is available and is a planned upgrade after reading its upgrade guide.
- **Provider lock files are generated on first init** and should be committed for the env roots (runbook step 10).

**Next steps**

- Move policy assignments to a management group, and give platform, dev and prod their own subscriptions.
- Add a tag-inheritance Modify policy (needs a managed identity and role assignment).
- Self-hosted runners (or Azure DevOps managed pools) inside the hub for data-plane operations.
- Drift detection: a scheduled `terraform plan -detailed-exitcode` that opens an issue when Azure differs from code.
- Publish modules with version tags so roots can upgrade independently.

**At 10× scale** (for example 20 product teams): one subscription per team and environment created by a subscription-vending module, policy at management group level, Virtual WAN or Azure Virtual Network Manager instead of hand-made peering, modules in a private registry with semantic versions, and a platform team that owns `modules/` while product teams own their env roots.

</details>

## License

MIT
