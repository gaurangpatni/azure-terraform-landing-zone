# 0004. Two cost profiles: trial and production

- Status: accepted
- Date: 2026-12-07

## Context

Azure Firewall and Azure Bastion are billed per hour while they exist, whether or not traffic flows. A learner on a free or trial subscription cannot keep them running, but a real landing zone needs central egress control and admin access without public IPs.

## Decision

`cost_profile` on the Platform sheet selects one of two profiles:

| | trial | production |
|---|---|---|
| Azure Firewall (Standard) + egress routes from every spoke | off | on, zone-redundant |
| Azure Bastion (Basic) | off | on |
| Everything else (hub, DNS, policy, logs, private endpoints) | same | same |

Per-app sizing comes from the row: `compute_size` maps to SKUs, and `environment = prod` adds zone redundancy and at least two instances.

## Why

- The same code and the same tests cover both profiles; only two booleans differ.
- The trial profile still shows the full security model (private endpoints, NSGs, policy, Entra ID-only access), so nothing important is faked.

## Consequences

- On the trial profile, spokes have no central egress filtering; the converter warns when a prod row is used with it.
- Firewall Standard has no IDPS or TLS inspection. Moving to Premium is a one-line SKU change on the policy and firewall, at a higher hourly price (Checkov `CKV_AZURE_220` is skipped with this reason).
