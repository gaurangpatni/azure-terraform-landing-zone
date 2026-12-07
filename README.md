# Azure Terraform Landing Zone

Architects describe each application in an Excel workbook; a tested converter turns every row into Terraform input, and a GitHub Actions pipeline deploys a hub-and-spoke platform plus one secured landing zone per app (IaaS, PaaS or serverless). Built for 100+ three-tier apps.

[![ci](https://github.com/gaurangpatni/azure-terraform-landing-zone/actions/workflows/ci.yml/badge.svg)](https://github.com/gaurangpatni/azure-terraform-landing-zone/actions/workflows/ci.yml)
![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.9-7B42BC)
![Python](https://img.shields.io/badge/Python-3.12-3776AB)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

> Designed for Azure; every app is planned in CI against mocked Azure APIs; it has not been deployed by CI. Deployment runbook included.

## Business case

**Scenario:** a US legal-services company runs case-management, settlement-payment and document apps on Azure. A small platform team must host more than 100 three-tier apps from several product teams. Client and finance data flow through them, and the company is audited every year.

**The problem.** Teams request networks by email and the platform team builds each one by hand. IP ranges overlap, some databases are reachable from the internet, tags are missing, and a new app waits weeks for its environment.

**Why it costs the business**

- **Slow onboarding.** Every new app is a ticket queue and a hand-built environment.
- **Audit findings.** No consistent controls and no change history across 100+ environments.
- **Security exposure.** Public data endpoints and shared admin passwords are found late.
- **Cost leakage.** Resources without an owner or cost centre are never switched off.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/current-state-dark.svg">
  <img src="docs/images/current-state-light.svg" alt="Current state: a product team emails a request for a new app, it waits weeks in the platform team's ticket queue, and an engineer builds the network, database and VMs by hand in the Azure portal. Four example apps end up different: two share the IP range 10.1.0.0/16, two databases are public, two apps have no owner or cost-centre tags and two use a shared VM admin password. The yearly audit finds these months later, along with no record of who changed what. Cost to the business: slow onboarding, audit findings, security exposure and cost leakage." width="100%">
</picture>

## Solution

Architects fill one row per app in a workbook. Everything after that is code, review and pipeline.

- **Excel in, Terraform out.** `tools/lzconfig` checks every row, gives each app a fixed IP range from a lock file, and writes one `tfvars.json` per app. Reviewers read the JSON diff in the pull request ([ADR 0001](docs/adr/0001-excel-workbook-as-the-source.md)).
- **Three patterns, one baseline.** Each row picks `iaas`, `paas` or `serverless`. All three get the same private networking, Entra ID-only access, logging, budget and policy.
- **Built for 100+ apps.** One resource group, spoke and state file per app; the pipeline plans and applies only the apps that changed ([ADR 0002](docs/adr/0002-resource-group-per-app-and-state-per-app.md)).
- **Guardrails in Azure, not only in code.** Built-in Azure Policy denies non-compliant resources on every subscription, whoever creates them.
- **No stored cloud credentials.** GitHub Actions signs in with OIDC; apps use managed identities.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/flow-dark.svg">
  <img src="docs/images/flow-light.svg" alt="Delivery flow: an architect fills a row in landing-zone.xlsx; the converter validates it, allocates a fixed IP range and writes tfvars.json; the pull request runs CI (workbook check, 120-app scale test, plan every app against mocks); after merge, deploy.yml applies the platform then only the changed apps, each after its environment's approval; Azure gets one resource group, spoke and state per app." width="100%">
</picture>

## Architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/architecture-dark.svg">
  <img src="docs/images/architecture-light.svg" alt="Architecture: governance (Azure Policy, budgets, activity logs) covers every subscription. The platform subscription holds management (Log Analytics, alerts, Terraform state) and a hub VNet with Azure Firewall and Bastion on the production profile and private DNS zones. Three app spokes peer with the hub: IaaS (Application Gateway WAF, web and app VM scale sets, Azure SQL private endpoint), PaaS (WAF, web and API App Service apps with private endpoints, PostgreSQL) and serverless (Functions Flex Consumption, storage and Cosmos DB private endpoints)." width="100%">
</picture>

**The three app patterns**

| | IaaS | PaaS | Serverless |
|---|---|---|---|
| Web tier | VM scale set behind Application Gateway WAF or an internal load balancer | App Service web app, private endpoint | Function app (Flex Consumption), private endpoint |
| App tier | VM scale set behind an internal load balancer | App Service API app, private endpoint | (same function app) |
| Data tier | Azure SQL or PostgreSQL, private endpoint | Azure SQL or PostgreSQL, private endpoint | Cosmos DB + storage, private endpoints |
| Outbound | spoke subnets → hub firewall | VNet integration → hub firewall | delegated subnet (`Microsoft.App/environments`) → hub firewall |
| Sign-in | Entra ID SSH login, managed identity | managed identity | managed identity, storage without keys |
| Code | [`modules/pattern-iaas`](modules/pattern-iaas/) | [`modules/pattern-paas`](modules/pattern-paas/) | [`modules/pattern-serverless`](modules/pattern-serverless/) |

**What every app gets**, from [`application/`](application/): its own resource group with team RBAC (Contributor in dev/test, Reader in prod), a spoke VNet from Microsoft's verified module peered to the hub, an NSG per subnet with tier-to-tier rules and an explicit deny, a private Key Vault, Application Insights, a monthly budget with alerts, and zone redundancy plus 2+ instances for prod rows.

**The platform**, from [`platform/`](platform/): Log Analytics (Entra ID-only), activity logs from every subscription, hub VNet with private DNS zones, Azure Firewall Standard and Bastion on the `production` profile ([ADR 0004](docs/adr/0004-trial-and-production-cost-profiles.md)), and 16 policy assignments per scope ([`modules/governance`](modules/governance/)).

## Tech stack

| Area | Tools |
|---|---|
| Infrastructure as code | Terraform `>= 1.9` (CI pins 1.17.3), `hashicorp/azurerm` 4.x, `Azure/azapi` 2.x, Azure Verified Module `avm-res-network-virtualnetwork` v0.23.0 (pinned to its commit) |
| Configuration | Excel workbook with dropdowns, Python 3.12 converter (`openpyxl`), IP allocation lock file |
| Cloud | Azure: VNet, peering, NSG, route tables, Azure Firewall, Bastion, Private Endpoint, Private DNS, Application Gateway WAF v2, VM Scale Sets, App Service, Functions Flex Consumption, Azure SQL, PostgreSQL flexible server, Cosmos DB, Storage, Key Vault, Log Analytics, Application Insights, Azure Policy, budgets, managed identities |
| CI/CD | GitHub Actions, OIDC workload identity federation, GitHub environments with required reviewers, matrix deploy of changed apps |
| Quality and security | `pytest`, `terraform test` with mock providers, `terraform fmt` / `validate`, TFLint 0.66 + azurerm ruleset, Checkov 3.4.14, actionlint, hash-locked Python dependencies |

## Features demonstrated

- **Excel-to-Terraform converter with real validation.** Every rule (names, GUIDs, emails, pattern/database combinations, prod instance counts, overlapping ranges) reports the sheet and row ([`tools/lzconfig/model.py`](tools/lzconfig/model.py)).
- **Deterministic IP allocation for 100+ apps.** A lock file keeps every app's range for life; new apps take the lowest free block; removed apps stay reserved until released ([`tools/lzconfig/ipam.py`](tools/lzconfig/ipam.py)).
- **`for_each` over nested maps.** Subnet layouts per pattern, security rules per subnet role (flattened into one map), policy × subscription assignments, private endpoints per storage service, role assignments per identity.
- **One app root, three patterns.** The same Terraform root deploys any row; the pattern, database and ingress modules switch on `count`.
- **Tests that need no Azure account.** 35 Python tests (including a 120-app scale test), Terraform tests for each module, and CI plans **every generated app file** through the real app root with mocked providers.
- **Least-privilege pipeline.** A read-only identity plans; a deploy identity applies only inside approved GitHub environments, and its role-assignment rights exclude Owner, User Access Administrator and RBAC Administrator.
- **Security baseline as code** with every exception documented next to the resource: Checkov passes 131 checks with 21 skips, each with its reason ([ADR 0005](docs/adr/0005-security-baseline-and-known-gaps.md)).
- **Supply-chain care.** Microsoft's VNet module pinned to a commit hash; Python dependencies installed with `--require-hashes`; tool versions pinned in CI.

## CI/CD pipeline

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/pipeline-dark.svg">
  <img src="docs/images/pipeline-light.svg" alt="Pipeline: ci.yml runs on pull_request, push to main and workflow_dispatch. Five jobs run in parallel: config (pytest with the 120-app scale test, lzconfig check), fmt, validate and test for 12 folders with the app root tested once per generated app, TFLint and Checkov. The gate job needs all five. On pull requests, detect finds the changed landing zones and plan runs a read-only plan for each, five at a time; plan is skipped until Azure is connected. After merge, deploy.yml runs detect, then the platform after the platform environment's approval, then the changed apps five at a time, each after its dev, test or prod environment's approval, into Azure with one resource group, spoke and state per app. A manual run can destroy one removed app." width="100%">
</picture>

| Job | What it checks | Why it matters | File |
|---|---|---|---|
| Workbook and converter | `pytest` (35 tests, 120-app scale), `lzconfig check`, repository file checks | The generated files reviewers read are exactly what the workbook says | [`ci.yml`](.github/workflows/ci.yml) |
| Format | `terraform fmt -check -recursive` | Small, readable diffs | [`ci.yml`](.github/workflows/ci.yml) |
| Validate and test (×12) | `init -backend=false`, `validate`, `terraform test` per module and root; the app root is tested once **per generated app** | Every Excel row is checked by Terraform's own validation before it reaches Azure | [`ci.yml`](.github/workflows/ci.yml) |
| TFLint | Terraform rules (preset `all`) + azurerm ruleset | Invalid SKUs, unused declarations, missing docs | [`.tflint.hcl`](.tflint.hcl) |
| Checkov | Security scan, pinned version | Public endpoints, weak TLS, missing logs blocked before merge | [`ci.yml`](.github/workflows/ci.yml) |
| Plan (pull requests) | Real plan of the platform or apps the PR changes, read-only identity | Reviewers see the Azure change, not only the code change. **Skipped until Azure is connected** | [`ci.yml`](.github/workflows/ci.yml) |
| Deploy (after merge) | Platform first, then changed apps five at a time, each behind its environment's approval; manual destroy of removed apps | Only what changed is touched, and prod needs a reviewer | [`deploy.yml`](.github/workflows/deploy.yml) |

Workflow defaults: `permissions: contents: read`, `id-token: write` only on jobs that sign in, one run per branch, action versions pinned to major tags, tool versions pinned.

<details>
<summary><strong>Security, governance and other considerations</strong> (by Well-Architected pillar)</summary>

### Security

- No secrets anywhere: GitHub OIDC for the pipeline, managed identities for apps, no storage keys (state and function storage have shared keys turned off), no database passwords (Entra ID-only on SQL, PostgreSQL and Cosmos DB).
- Public network access off on every data service, Key Vault and App Service app; private endpoints with central private DNS.
- NSG per subnet: web accepts only the WAF (or the hub), app accepts only web, data accepts only its own spoke; every subnet ends with an explicit deny of other VNet traffic.
- Application Gateway WAF v2 in Prevention mode (OWASP 3.2); TLS 1.2 minimum everywhere.
- VMs: no public IPs, Trusted Launch (secure boot, vTPM), encryption at host, Entra ID SSH login.
- Azure Policy (enforce or audit-only), Microsoft cloud security benchmark in audit mode.

### Reliability

- Prod rows: zone-redundant VM scale sets, App Service plans, Application Gateway, Azure SQL, PostgreSQL (general-purpose sizes) and Cosmos DB; at least two instances enforced by the converter.
- One state file per app limits the blast radius of a failed apply; state storage is geo- and zone-redundant with blob versioning.
- App Service auto-heal recycles failing workers; health probes on every load balancer and gateway.

### Cost optimization

- `trial` profile leaves out the per-hour hub services; small sizes use serverless or burstable SKUs (Azure SQL serverless auto-pauses, Cosmos DB serverless outside prod).
- Every app has its own monthly budget with actual and forecast alerts to its owner; four tags (owner, cost-centre, environment, data-classification) are required by policy.

### Operational excellence

- Architects change a spreadsheet; reviewers read a JSON diff and a plan; the pipeline does the rest.
- Every resource logs to one workspace; activity logs from every subscription.
- Decisions recorded as ADRs; a zero-knowledge runbook with a What / Why / Check for each step.

### Performance efficiency

- Spoke sizes `/24` to `/22` per app; the subnet layout grows with the spoke.
- Private endpoints keep data traffic on the Microsoft network; Functions Flex Consumption scales per app up to its configured maximum.

</details>

<details>
<summary><strong>Design decisions</strong></summary>

| # | Decision | Main reason |
|---|---|---|
| [0001](docs/adr/0001-excel-workbook-as-the-source.md) | Excel workbook as the source; generated files reviewed in the PR | Architects use the tool they know; reviewers see plain JSON; IPs never move |
| [0002](docs/adr/0002-resource-group-per-app-and-state-per-app.md) | Resource group, spoke and state per app; optional own subscription | Works on any Azure agreement; small blast radius; plans scale with change, not with app count |
| [0003](docs/adr/0003-avm-for-the-network-plain-azurerm-elsewhere.md) | Azure Verified Module for the VNet, plain azurerm elsewhere | Microsoft-maintained networking; short, reviewable code for the rest |
| [0004](docs/adr/0004-trial-and-production-cost-profiles.md) | Trial and production cost profiles | Same code and tests; firewall and Bastion only when they are paid for |
| [0005](docs/adr/0005-security-baseline-and-known-gaps.md) | Security baseline and known gaps | One page for what is enforced and what is not yet done |

</details>

<details>
<summary><strong>Project structure</strong></summary>

```text
.
├── config/
│   ├── landing-zone.xlsx          # the workbook architects fill in
│   ├── ipam.lock.json             # every IP range ever handed out
│   └── generated/                 # platform.tfvars.json + apps/<app>-<env>.tfvars.json
├── tools/lzconfig/                # converter: workbook, validation, IP allocation, rendering, CLI
├── tests/                         # pytest: rules, CI check, 120-app scale test
├── bootstrap/                     # one-time: state storage + GitHub OIDC identities
├── platform/                      # management, hub, governance (deployed once)
├── application/                   # one app landing zone (deployed once per row)
├── modules/
│   ├── naming/                    # names for every resource; no resources
│   ├── governance/                # built-in Azure Policy assignments
│   ├── hub/                       # hub VNet (AVM), firewall, Bastion, private DNS
│   ├── spoke/                     # spoke VNet (AVM), NSGs from nested maps, routes, peering, DNS links
│   ├── database/                  # Azure SQL, PostgreSQL or Cosmos DB with private endpoint
│   ├── ingress/                   # Application Gateway WAF v2
│   └── pattern-iaas, pattern-paas, pattern-serverless/
├── docs/                          # RUNBOOK.md, adr/, diagrams/build_diagrams.py, images/
├── scripts/check_files.py         # repository limits, links, wording, SVG rules
└── .github/workflows/             # ci.yml (checks, PR plans), deploy.yml (apply, destroy)
```

</details>

<details>
<summary><strong>Deploy it yourself</strong></summary>

Follow [docs/RUNBOOK.md](docs/RUNBOOK.md). In short: register providers, fill the Platform and Apps sheets, `python -m tools.lzconfig generate`, run `bootstrap/` once from your computer, add the seven repository variables it prints, create four GitHub environments, and push. The pipeline does everything after that.

This creates billed resources. Read the cost warning in the runbook and its clean-up section.

</details>

<details>
<summary><strong>Limitations and next steps</strong></summary>

**Limitations**

- **Not deployed by this repository's CI.** CI validates, tests, scans and mock-plans every app; the Azure plan and deploy jobs run once the repository variables are set.
- **HTTP listener on Application Gateway** until a certificate is added (runbook Part E).
- **Database users for app identities** in Azure SQL and PostgreSQL are one SQL statement each, run by an admin (runbook Part C).
- **GitHub-hosted runners are outside the network**, so the pipeline cannot write Key Vault secrets.
- **One region.** A second region needs a second hub and a region column in the workbook.
- **azurerm 4.x.** azurerm 5.0 is a planned upgrade after reading its upgrade guide.

**Next steps**

- Subscription vending (needs an EA/MCA billing role) for apps that want their own subscription automatically.
- Azure Virtual Network Manager for peering beyond 500 spokes per hub, and IPAM pools instead of the lock file.
- Self-hosted runners in the hub for data-plane operations; drift detection with a scheduled plan.
- Azure Firewall Premium (IDPS, TLS inspection) for regulated workloads.

</details>

## License

MIT
