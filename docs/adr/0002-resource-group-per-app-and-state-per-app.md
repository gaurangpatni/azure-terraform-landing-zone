# 0002. One resource group, one spoke and one state file per app

- Status: accepted
- Date: 2026-12-07

## Context

Microsoft's landing zone guidance gives each workload its own subscription ("subscription vending"). Creating subscriptions from code needs an Enterprise Agreement or Microsoft Customer Agreement billing role, which most teams and every free trial do not have. With 100+ apps, one shared Terraform state would also make every plan slow and every mistake wide.

## Decision

- Default: each app row gets its own **resource group** and **spoke VNet** in a shared app subscription.
- The `subscription_id` column moves one app into its **own subscription** (created beforehand by whoever holds the billing role). Nothing else changes; the platform assigns its policies there too.
- Each app has its **own state file** (`apps/<app>-<env>.tfstate`). The app root finds the hub, Log Analytics and DNS zones **by name** (data sources) instead of reading the platform's state.

## Why

- Works with any Azure agreement, and upgrades to subscription-per-app one row at a time.
- A broken plan for one app cannot touch another app's resources or state; the pipeline plans only the apps that changed.
- Looking the platform up by name avoids giving every app pipeline read access to the platform's state.

## Consequences

- Apps in one subscription share its quotas and limits (for example vCPUs per region). Large apps should get their own subscription.
- A hub VNet supports 500 peerings by default, so beyond that the hub needs Azure Virtual Network Manager (1,000) or a second hub. See `docs/RUNBOOK.md`, Part E.
- Destroying an app is a deliberate manual workflow run, never a side effect of deleting a row.
