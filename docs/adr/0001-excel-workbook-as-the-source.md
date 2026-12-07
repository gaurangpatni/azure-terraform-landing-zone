# 0001. Architects describe apps in an Excel workbook; generated files are reviewed in the PR

- Status: accepted
- Date: 2026-12-07

## Context

The platform team has to onboard 100+ three-tier apps. The people who know each app (solution architects) work in Excel, not Terraform. Hand-written tfvars for 100+ apps drift apart, and IP ranges chosen by hand overlap.

## Decision

- `config/landing-zone.xlsx` is the only place app settings are entered: a **Platform** sheet (filled once) and an **Apps** sheet (one row per app per environment), with dropdowns and help text.
- `tools/lzconfig` validates every row and writes one `config/generated/apps/<app>-<env>.tfvars.json` per row plus `platform.tfvars.json`.
- IP ranges come from a lock file (`config/ipam.lock.json`). An app keeps its range for life; new apps get the lowest free block; removed rows stay reserved until released.
- The workbook **and** the generated files are committed in the same pull request. CI regenerates and fails if they differ (`python -m tools.lzconfig check`).
- Terraform reads the generated JSON and builds subnets, security rules, endpoints and role assignments with `for_each` over nested maps.

## Why

- Reviewers read a small JSON diff ("crm-prod: compute_size small → medium"), not a binary spreadsheet diff.
- Validation happens before Terraform: a wrong value is reported with its sheet and row number.
- The lock file makes IP allocation deterministic: reordering rows, or adding app 101, never moves app 1's network.
- Generating inside the pipeline was the alternative. It hides the real Terraform input from review, so it was rejected.

## Consequences

- One extra command for the architect (`generate`) before opening the PR; CI catches a forgotten run.
- The workbook is the one binary file in the repository (checked to stay under 200 KB).
- Changing the workbook's columns means changing `tools/lzconfig/workbook.py` and its tests together.
