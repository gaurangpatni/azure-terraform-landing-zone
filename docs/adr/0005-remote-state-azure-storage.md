# 0005. Remote state in Azure Storage, one state file per root

- Status: accepted
- Date: 2026-12-04

## Context

Terraform state records what exists. Local state on a laptop is lost easily, cannot be shared, and has no locking, so two people can apply at once and corrupt it.

## Decision

- Use the `azurerm` backend with a storage account created once by hand (RUNBOOK step 4), outside the Terraform it stores state for.
- One container, one state file (key) per root: `platform.tfstate`, `dev.tfstate`, `prod.tfstate`.
- The backend block is a partial configuration (`use_azuread_auth = true` only). Account, container and key are passed at `terraform init` with `-backend-config`, so nothing environment-specific is committed.
- Storage account settings: blob versioning, blob and container soft delete, shared-key access disabled, no public blob access, TLS 1.2 minimum, zone-redundant storage.
- Access with Entra ID roles (Storage Blob Data Contributor on the container), not account keys.

## Why

- The backend locks state with a blob lease during every plan and apply, so concurrent runs wait instead of colliding.
- Versioning and soft delete give a way back if state is damaged or deleted.
- Separate keys per root keep the blast radius small: a bad apply in dev cannot touch prod state.
- No storage keys means nothing secret in CI and access shows up in Entra ID sign-in and Azure activity logs.

## Consequences

- The state storage account is a bootstrap step outside Terraform. This avoids the chicken-and-egg problem of Terraform managing its own backend.
- dev and prod read platform resources with data sources by name (hub VNet, private DNS zone, Log Analytics), so `envs/platform` must be applied first.
