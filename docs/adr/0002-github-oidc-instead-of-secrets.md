# 0002. GitHub Actions signs in with OIDC, not a client secret

- Status: accepted
- Date: 2026-12-04

## Context

The pipeline needs to read and change Azure resources. The usual shortcut is a service principal with a client secret stored as a GitHub secret. Secrets expire, get copied, and are hard to audit.

## Decision

Use workload identity federation. Each Entra ID app registration has federated credentials that trust GitHub's OIDC issuer (`https://token.actions.githubusercontent.com`) for specific subjects only:

| App | Subject | Used by |
|---|---|---|
| plan (Reader + state access) | `repo:<owner>/<repo>:pull_request` | `plan` job on pull requests |
| plan | `repo:<owner>/<repo>:ref:refs/heads/main` | `plan` job on main, `deploy.yml` plan job |
| deploy (Contributor + Resource Policy Contributor + state access) | `repo:<owner>/<repo>:environment:<platform\|dev\|prod>` | `deploy.yml` apply job |

The workflow sets `id-token: write` only on jobs that log in. Client, tenant and subscription IDs are stored as repository variables, not secrets, because they are identifiers, not credentials.

## Why

- Nothing to rotate and nothing to leak. Tokens live for minutes and only exist inside a job.
- The subject claim ties a token to this repository and to a branch, PR or environment. A fork or another repo cannot use it.
- Read and write are separate identities. A pull request can plan but cannot apply; apply only happens inside a GitHub environment that can require a reviewer.

## Consequences

- Setup has more steps than pasting a secret (RUNBOOK steps 9 and 10).
- If the repository is renamed or moved, the federated credential subjects must be updated.
- PRs from forks cannot get a token, so the plan job is skipped for them.
