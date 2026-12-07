# 0003. Azure Verified Module for the VNet; plain azurerm for the rest

- Status: accepted
- Date: 2026-12-07

## Context

Azure Verified Modules (AVM) are Microsoft-maintained Terraform modules. Using them means less code to own. Each AVM module also brings its own provider requirements and opinions.

## Decision

- Hub and spoke VNets, subnets and peerings use **`avm-res-network-virtualnetwork` v0.23.0**, pinned to the tag's commit (`874b2d1…`) so the code cannot change without a pull request.
- Key Vault, Log Analytics, private DNS, NSGs, databases and compute are written with plain `azurerm` resources in this repository's own modules.
- The three app patterns (`modules/pattern-*`) are this repository's own code: they encode the platform team's decisions, not generic building blocks.

## Why

- The VNet module covers the fiddliest part (subnets with delegations, NSG and route-table links, peering in both directions) and is well tested by Microsoft.
- The other AVM modules (Key Vault, Log Analytics, private DNS, NSG) also require the `hashicorp/time` provider and AVM's interface conventions. For a handful of resources each, plain `azurerm` is shorter to read and review.
- Pinning to a commit hash is a supply-chain control: a tag can be moved in the source repository; a commit hash cannot.

## Consequences

- Upgrading the VNet module is a deliberate change: update the commit, read its changelog, run the tests.
- Tests mock the module's `azapi` resources with `override_resource`, because the module validates resource-ID formats.
- If the team later adopts more AVM modules, `docs/RUNBOOK.md` and this ADR should be updated together.
