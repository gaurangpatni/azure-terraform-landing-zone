# 0005. Security baseline, and what is deliberately left for later

- Status: accepted
- Date: 2026-12-07

## Context

Auditors and reviewers ask two questions: what is enforced, and what is not yet done. Both answers belong in one place.

## Decision: the baseline

| Control | Where |
|---|---|
| Azure Policy: allowed regions, four required tags, no public IP on NICs, Key Vault purge protection, no public network access on SQL / PostgreSQL / Cosmos DB / storage, HTTPS-only web and function apps, Microsoft cloud security benchmark (audit) | `modules/governance` |
| `policy_mode` starts as `enforce`; `audit-only` sets DoNotEnforce for a safe first rollout | Platform sheet |
| Data services: public network access off, private endpoint, Entra ID sign-in only (no passwords or keys) | `modules/database`, `modules/pattern-serverless` |
| NSG on every app subnet, tier-to-tier rules only, explicit deny of other VNet traffic | `modules/spoke` |
| No secrets anywhere: GitHub signs in with OIDC; apps use managed identities | `bootstrap/` |
| Deploy identity can grant roles but never Owner, User Access Administrator or RBAC Administrator (role-assignment condition) | `bootstrap/main.tf` |
| App team is Contributor in dev/test and Reader in prod; prod changes go through the pipeline | `application/main.tf` |
| Every resource sends logs to one Log Analytics workspace; activity logs from every subscription | `platform/`, all modules |

## Known gaps (accepted for now)

- **HTTP listener on Application Gateway.** HTTPS needs a certificate the organisation owns. Runbook Part E shows how to add it from Key Vault.
- **Database users for app identities** in Azure SQL and PostgreSQL are created with one SQL statement by a database admin (runbook Part C); Terraform has no first-party way to do it.
- **Flex Consumption zone redundancy** is not turned on for serverless apps yet.
- **Customer-managed keys** are not used; Microsoft-managed encryption applies everywhere.
- **GitHub-hosted runners** sit outside the network, so Key Vault secrets cannot be written from the pipeline. Self-hosted runners in the hub would close this.

Each gap that Checkov reports has an inline `#checkov:skip` with the reason next to the resource.
