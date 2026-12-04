# 0001. Hub-and-spoke VNets instead of Azure Virtual WAN

- Status: accepted
- Date: 2026-12-04

## Context

The scenario needs one shared network for common services (private DNS, Key Vault private endpoint, optional firewall and Bastion) and isolated networks for dev and prod. Azure offers two common patterns: a self-managed hub VNet with peered spokes, or Azure Virtual WAN with a Microsoft-managed virtual hub.

## Decision

Use a self-managed hub VNet (`modules/network-hub`) and one spoke VNet per environment (`modules/network-spoke`), connected with VNet peering in both directions.

## Why

- One region and two spokes. Virtual WAN pays off with many regions, branches or VPN/ExpressRoute sites; none exist here.
- A hub VNet costs nothing while idle. A Virtual WAN hub is billed per hour from the moment it exists.
- Every route and NSG is visible in Terraform and in code review. With Virtual WAN, part of the routing is managed by the platform.
- Spokes cannot reach each other (peering is not transitive), so dev cannot talk to prod unless someone adds a firewall rule on purpose.

## Consequences

- Spoke-to-spoke or on-premises traffic needs Azure Firewall (or an NVA) plus route tables. The code supports this (`enable_firewall`, `firewall_private_ip`), but it is off by default.
- At many regions or many branch sites, revisit this decision; Virtual WAN would remove manual peering and route management.
