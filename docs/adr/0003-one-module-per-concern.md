# 0003. One module per concern, composed by thin environment roots

- Status: accepted
- Date: 2026-12-04

## Context

The problem in the scenario is that every environment is built differently. If dev and prod each contain their own copy of the resource definitions, they will drift apart again, just in code instead of the portal.

## Decision

- `modules/` holds one module per concern: `naming`, `network-hub`, `network-spoke`, `key-vault`, `log-analytics`, `policy`, `budget`.
- `envs/platform`, `envs/dev` and `envs/prod` only compose modules and set sizes and address ranges. They contain no resource logic beyond resource groups.
- Names and the mandatory tags come from `modules/naming`, which creates no resources.
- Modules never create resource groups. The root decides where things live.
- Every module has validation on inputs that would otherwise fail late at apply time (CIDR blocks, name lengths, allowed values), and a `terraform test` file with a mocked provider.

## Why

- dev and prod run the same code. The only differences are the values in `main.tf` locals and tfvars, and they are easy to review side by side.
- Small modules are easy to test without Azure: the tests check naming, tags, flags and wiring with `mock_provider`.
- A security fix (for example, a Key Vault setting) is made once and reaches every environment.

## Consequences

- More files than a single flat configuration.
- Modules are referenced by local path, not a registry version. A change to a module affects every root at the next apply. For more teams, publish modules to a private registry with version tags so each root can upgrade on its own schedule.
