# 0004. Guardrails with built-in Azure Policy definitions

- Status: accepted
- Date: 2026-12-04

## Context

Terraform only controls what goes through Terraform. Someone with portal access can still create a resource in the wrong region, without tags, or with a public IP. The scenario needs guardrails that apply to everyone.

## Decision

Assign built-in policy definitions at subscription scope from `modules/policy`, referenced by their fixed definition ID:

| Built-in definition | ID | Effect here |
|---|---|---|
| Allowed locations | `e56962a6-4747-49cd-b67b-bf8b01975c4c` | Deny outside `allowed_locations` |
| Allowed locations for resource groups | `e765b5de-1225-4ba3-bd56-1ac6695af988` | Deny outside `allowed_locations` |
| Require a tag on resource groups | `96670d01-0a4d-4649-9c89-2d3abc0a5025` | Deny; one assignment per mandatory tag |
| Network interfaces should not have public IPs | `83a86a26-fd1f-447c-b59d-e51f44264114` | Deny |
| Key vaults should have deletion protection enabled | `0b60c0b2-2dc2-4e1c-b5c9-abbed971de53` | Deny (configurable) |

`enforce = false` switches all assignments to report-only (DoNotEnforce), for rolling out to a subscription that already has resources.

## Why

- Built-ins are maintained by Microsoft and well understood by auditors. No custom JSON to test or maintain.
- Policy works for every caller: Terraform, CLI, portal.
- Checkov checks the code before merge; Azure Policy checks the live subscription. They overlap on purpose.

## Consequences

- Tags are required on resource groups, not on every resource. Resources get their tags from Terraform (`module.naming.tags`). Inheriting tags from the resource group with a Modify policy needs a managed identity and a role assignment; that is listed as a next step.
- Subscription scope fits one subscription. With several subscriptions, move the assignments to a management group (`azurerm_management_group_policy_assignment`) so new subscriptions get them automatically.
