# Runbook: from an empty Azure subscription to running app landing zones

> **Status of this runbook.** It has **not** been run end to end by this repository's CI. CI proves the code is valid, tested and scanned, and plans every app against mocked Azure APIs. The commands below follow current `az`, `terraform` and `gh` syntax. Read the **Check** after each step and use [Troubleshooting](#troubleshooting) if something differs.

**Who this is for:** someone who has never used Terraform or this repository. Every step says **what** to do, **why**, and how to **check** it worked.

**How the work is split:**

| Part | Who | How often | Where |
|---|---|---|---|
| [A. Prerequisites](#part-a-prerequisites) | platform engineer | once | Azure portal, your computer |
| [B. One-time setup](#part-b-one-time-setup) | platform engineer | once | your computer, then GitHub |
| [C. Add or change an app](#part-c-add-or-change-an-app) | architect + reviewer | every app | Excel, pull request |
| [D. Remove an app](#part-d-remove-an-app) | platform engineer | rarely | pull request, Actions tab |
| [E. Going live and growing](#part-e-going-live-and-growing) | platform team | once per stage | workbook, Azure |

Only Part B touches Azure from your computer, and only once: the pipeline cannot sign in to Azure until something has created its identity. After that, every change is a row in Excel and a pull request.

**Cost warning.** This deploys real, billed resources. The `trial` profile leaves out Azure Firewall and Azure Bastion (billed per hour even when idle), but private endpoints, App Service plans, databases, VMs and Application Gateway are billed while they exist. The example workbook includes an Application Gateway WAF (two apps) and VM scale sets; delete those rows if you only want to see the platform. Check prices in the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/) and run [Clean up](#clean-up) when you are done.

**Conventions:** replace `<values in angle brackets>`. Lines starting with `#` in code blocks are comments. Commands are for Bash (macOS, Linux, or Git Bash/WSL on Windows).

## Contents

- [Part A. Prerequisites](#part-a-prerequisites)
- [Part B. One-time setup](#part-b-one-time-setup)
- [Part C. Add or change an app](#part-c-add-or-change-an-app)
- [Part D. Remove an app](#part-d-remove-an-app)
- [Part E. Going live and growing](#part-e-going-live-and-growing)
- [Troubleshooting](#troubleshooting)
- [Clean up](#clean-up)

---

## Part A. Prerequisites

### A1. Azure subscriptions and your role

**What.** At least one Azure subscription where you are **Owner**. One is enough to start: the same subscription can be the platform subscription and the default app subscription.

**Why.** Setup creates role assignments and Azure Policy assignments. Contributor cannot do either.

**Do.** Sign in to the [Azure portal](https://portal.azure.com) → **Subscriptions** → your subscription → **Access control (IAM)** → **View my access**. No subscription yet? Start with an [Azure free account](https://azure.microsoft.com/free/).

**Check.** Your account shows the **Owner** role at subscription scope. Note the **Subscription ID** (a GUID).

Docs: [Assign Azure roles in the portal](https://learn.microsoft.com/azure/role-based-access-control/role-assignments-portal), [Azure built-in roles](https://learn.microsoft.com/azure/role-based-access-control/built-in-roles).

### A2. Tools on your computer

**What.** Install five free tools and Excel (or LibreOffice Calc).

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com/downloads](https://git-scm.com/downloads) | `git --version` |
| Python | 3.12 or newer | [python.org/downloads](https://www.python.org/downloads/) | `python3 --version` |
| Terraform | 1.9 or newer | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| Azure CLI | 2.60 or newer | [Install the Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) | `az version` |
| GitHub CLI (optional) | any recent | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Excel or [LibreOffice Calc](https://www.libreoffice.org/download/) | any | | opens `.xlsx` with dropdowns |

**Why.** Python runs the Excel converter; Terraform and the Azure CLI run the one-time bootstrap; the GitHub CLI saves typing in B8 (the web UI works too).

**Check.** Every command in the last column prints a version.

### A3. Register Azure resource providers

**What.** Tell each subscription you will use which Azure services it may create.

**Why.** New subscriptions only have a few providers registered. Terraform fails with `MissingSubscriptionRegistration` otherwise.

**Do.**

```bash
az login
az account set --subscription "<subscription-id>"
for ns in Microsoft.Network Microsoft.Compute Microsoft.Web Microsoft.App Microsoft.Storage \
          Microsoft.KeyVault Microsoft.Sql Microsoft.DBforPostgreSQL Microsoft.DocumentDB \
          Microsoft.OperationalInsights Microsoft.Insights Microsoft.ManagedIdentity \
          Microsoft.PolicyInsights Microsoft.Consumption; do
  az provider register --namespace "$ns"
done
```

Repeat for each app subscription you put in the workbook.

**Check.** After a few minutes every line says `Registered`:

```bash
az provider list --query "[?registrationState!='Registered' && starts_with(namespace,'Microsoft.')].namespace" -o tsv | grep -E "Network|Compute|Web|App$|Storage|KeyVault|Sql|PostgreSQL|DocumentDB|OperationalInsights|Insights|ManagedIdentity|PolicyInsights|Consumption" || echo "all registered"
```

Docs: [Resource providers and types](https://learn.microsoft.com/azure/azure-resource-manager/management/resource-providers-and-types). `Microsoft.App` is needed for the Functions Flex Consumption subnet delegation ([Functions networking options](https://learn.microsoft.com/azure/azure-functions/functions-networking-options)).

### A4. Turn on encryption at host (only if you have IaaS rows)

**What.** Register the `EncryptionAtHost` feature once per app subscription.

**Why.** IaaS VMs encrypt their temporary disks and caches on the host. Azure rejects the VM scale set until the feature is registered.

**Do.**

```bash
az feature register --namespace Microsoft.Compute --name EncryptionAtHost
az feature show --namespace Microsoft.Compute --name EncryptionAtHost --query properties.state -o tsv   # repeat until Registered
az provider register --namespace Microsoft.Compute
```

**Check.** The second command prints `Registered`. Docs: [Enable encryption at host with the Azure CLI](https://learn.microsoft.com/azure/virtual-machines/linux/disks-enable-host-based-encryption-cli).

### A5. An Entra ID group per app team

**What.** One Microsoft Entra ID security group for each app team, and its **object ID**.

**Why.** The workbook column `admin_group_object_id` gives that group access to its app (Contributor in dev/test, Reader in prod) and makes it the database administrator. Access goes to groups, never to individual people.

**Do.**

```bash
az ad group create --display-name "crm-admins" --mail-nickname "crm-admins"
az ad group show --group "crm-admins" --query id -o tsv
az ad group member add --group "crm-admins" --member-id "$(az ad signed-in-user show --query id -o tsv)"
```

**Check.** The second command prints a GUID. Copy it into the workbook in B3.

### A6. Your own GitHub repository

**What.** A copy of this repository in your GitHub account.

**Why.** The pipeline runs in your repository, and the Azure identities created in B6 trust only that repository. A **public** repository gets required reviewers on environments for free.

**Do.** On GitHub, select **Use this template** or **Fork**, then clone it:

```bash
git clone https://github.com/<owner>/<repo>.git
cd <repo>
```

**Check.** `git remote -v` shows your repository.

---

## Part B. One-time setup

### B1. Install the converter and run its tests

**What.** Create a Python virtual environment with the pinned, hash-checked dependencies.

**Why.** The converter turns the workbook into Terraform input. Running its tests first proves your Python setup matches CI.

**Do.**

```bash
python3 -m venv .venv
source .venv/bin/activate          # Windows PowerShell: .venv\Scripts\Activate.ps1
pip install --require-hashes -r requirements.txt
python -m pytest -q tests
```

**Check.** The last line says `35 passed`.

### B2. Fill in the Platform sheet

**What.** Open `config/landing-zone.xlsx` → sheet **Platform**. Column C explains every setting.

**Why.** These values are shared by every app: name prefix, region, address ranges, subscriptions, cost profile and policy mode.

**Do.** Change at least:

| Setting | Set it to |
|---|---|
| `org_prefix` | 2-5 lowercase letters, for example your company initials |
| `platform_subscription_id`, `default_app_subscription_id` | your subscription ID from A1 (the same one is fine) |
| `alert_email`, `platform_owner` | a mailbox you read |
| `cost_profile` | `trial` to start |
| `policy_mode` | `audit-only` for a first rollout into an existing subscription, else `enforce` |

Leave the address ranges unless they overlap your company network: `hub_address_space` must be a `/22`, `spoke_address_pool` must not overlap it.

**Check.** Save and close the file. Excel must be closed before the next step (it locks the file).

### B3. Fill in the Apps sheet

**What.** One row per application per environment. The four example rows show one of each pattern.

**Why.** Each row becomes one app landing zone: resource group, spoke network, Key Vault, telemetry, budget, database and compute.

**Do.** For each row, put the group object ID from A5 into `admin_group_object_id` and a real mailbox into `owner_email`. Use the dropdowns; hover over a column header to read its rules. To start cheaply, keep only the `events-dev` row (serverless, no Application Gateway).

**Check.** Every dropdown cell shows a value from its list.

### B4. Generate the Terraform input files

**What.** Run the converter.

**Why.** It checks every row, gives each new app an IP range from the lock file, and writes `config/generated/*.tfvars.json`, the only input Terraform reads.

**Do.**

```bash
python -m tools.lzconfig generate
git status --short config/
```

**Check.** It prints `ok: platform + N app landing zones written`. If it prints `The workbook has problems`, each line names the sheet, row and reason: fix the workbook and run it again. Warnings (for example a prod row on the trial profile) are allowed.

### B5. Sign in to Azure

**What.** Sign in with the Owner account from A1.

**Why.** The bootstrap in B6 creates role assignments, which needs Owner. This is the only time Terraform runs with your own account.

**Do.**

```bash
az login
az account set --subscription "<platform-subscription-id>"
az account show --query "{name:name, id:id, user:user.name}" -o table
```

**Check.** The table shows the platform subscription and your account.

### B6. Run the bootstrap

**What.** Create the Terraform state storage and the two identities GitHub Actions will use.

**Why.** The pipeline signs in with OpenID Connect (OIDC): GitHub issues a short-lived token and Azure trusts it through federated credentials on two managed identities. There is no password or client secret anywhere. **plan** (read-only) is trusted for pull requests and `main`; **deploy** is trusted only inside the GitHub environments `platform`, `dev`, `test` and `prod`.

**Do.**

```bash
cd bootstrap
terraform init
terraform plan -var="github_repository=<owner>/<repo>" -out=tfplan
terraform apply tfplan
terraform output github_variables
cd ..
```

**Check.** The output lists seven values (`AZURE_TENANT_ID`, `AZURE_CLIENT_ID_PLAN`, `AZURE_CLIENT_ID_DEPLOY`, `TFSTATE_*`, `AZURE_SUBSCRIPTION_ID`). In the portal, resource group `rg-<org>-tfstate-platform-<region>` holds a storage account and two managed identities.

Docs: [Configuring OpenID Connect in Azure](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-azure), [azurerm backend](https://developer.hashicorp.com/terraform/language/backend/azurerm). The deploy identity's role-assignment rights carry a condition that blocks Owner, User Access Administrator and RBAC Administrator ([Microsoft's example](https://learn.microsoft.com/azure/role-based-access-control/delegate-role-assignments-examples)).

### B7. Move the bootstrap state into Azure

**What.** Copy the bootstrap's state file from your computer into the storage account it just created.

**Why.** State on a laptop gets lost. Storage keys are disabled on the account, so you sign in with Entra ID and need a data role first.

**Do.**

```bash
SA=$(terraform -chdir=bootstrap output -json github_variables | python3 -c "import json,sys;print(json.load(sys.stdin)['TFSTATE_STORAGE_ACCOUNT'])")
RG=$(terraform -chdir=bootstrap output -json github_variables | python3 -c "import json,sys;print(json.load(sys.stdin)['TFSTATE_RESOURCE_GROUP'])")
az role assignment create --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --role "Storage Blob Data Contributor" \
  --scope "$(az storage account show -n "$SA" -g "$RG" --query id -o tsv)"
printf 'terraform {\n  backend "azurerm" {}\n}\n' > bootstrap/backend.tf
terraform -chdir=bootstrap init -migrate-state \
  -backend-config="resource_group_name=$RG" -backend-config="storage_account_name=$SA" \
  -backend-config="container_name=tfstate" -backend-config="key=bootstrap.tfstate" \
  -backend-config="use_azuread_auth=true"
```

Role assignments can take up to five minutes to apply; if `init` says `AuthorizationPermissionMismatch`, wait and run it again. Answer `yes` when asked to copy the state.

**Check.** In the portal: storage account → **Containers** → `tfstate` shows `bootstrap.tfstate`. Then delete the local copies: `rm bootstrap/terraform.tfstate bootstrap/terraform.tfstate.backup`.

### B8. Add the GitHub repository variables

**What.** Store the seven bootstrap outputs as repository **variables** (not secrets: they are identifiers, not credentials).

**Why.** The workflows read them to sign in and find the state. Until they exist, the Azure jobs are skipped and CI stays green.

**Do** (GitHub CLI):

```bash
terraform -chdir=bootstrap output -json github_variables \
  | python3 -c "import json,sys;[print(f'{k}={v}') for k,v in json.load(sys.stdin).items()]" > /tmp/lz-vars.env
gh variable set -f /tmp/lz-vars.env --repo <owner>/<repo>
```

Or in the browser: repository → **Settings** → **Secrets and variables** → **Actions** → **Variables** → **New repository variable**, once per value.

**Check.** `gh variable list --repo <owner>/<repo>` shows all seven.

### B9. Create the GitHub environments

**What.** Create environments `platform`, `dev`, `test` and `prod`. Add yourself (or a team) as **required reviewer** on `platform` and `prod`, and allow only the `main` branch to deploy to them.

**Why.** The deploy identity only works inside these environments, and a required reviewer must approve before anything reaches the platform or prod.

**Do.** Repository → **Settings** → **Environments** → **New environment**. For `platform` and `prod`: tick **Required reviewers**; under **Deployment branches and tags** choose **Selected branches** and add `main`.

**Check.** Four environments are listed. Docs: [Managing environments for deployment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

### B10. Add the break-glass SSH key (only if you have IaaS rows)

**What.** A public SSH key for the VM scale sets, stored as the variable `SSH_PUBLIC_KEY`.

**Why.** Azure requires a key on Linux VMs. People sign in with their Entra ID accounts through Bastion instead; the key is only for emergencies. Only the public half goes to GitHub.

**Do.**

```bash
ssh-keygen -t ed25519 -f ~/.ssh/lz_breakglass -C "landing-zone break-glass"
gh variable set SSH_PUBLIC_KEY --repo <owner>/<repo> < ~/.ssh/lz_breakglass.pub
```

Keep `~/.ssh/lz_breakglass` (the private half) in your password manager.

**Check.** `gh variable list` shows `SSH_PUBLIC_KEY`.

### B11. First deployment

**What.** Commit the workbook and generated files, push to `main`, and approve the deployment.

**Why.** The deploy workflow deploys the platform first (hub, logs, policy), then the apps. It deploys whatever files changed; on a first setup that is everything.

**Do.**

```bash
git add config/ bootstrap/backend.tf
git commit -m "Configure landing zone"
git push
```

Then on GitHub: **Actions** → **deploy** → the running workflow → **Review deployments** → approve `platform`. When the platform job is green, approve each app (dev and test apps start without approval unless you added reviewers).

**Check.** Every job is green. The platform job takes the longest, especially on the production profile (the firewall alone can take 10-15 minutes).

### B12. Verify

**What.** Look at what was built.

**Do.**

```bash
P=<org_prefix>
az group list --query "[?starts_with(name,'rg-$P-')].name" -o table
az network vnet peering list -g rg-$P-hub-platform-<region-code> --vnet-name vnet-$P-hub-platform-<region-code> \
  --query "[].{name:name, state:peeringState}" -o table
az policy assignment list --query "[?starts_with(name,'$P-')].{name:name, mode:enforcementMode}" -o table
```

**Check.**

- One resource group for management, hub and state, plus one per app row.
- Every peering is `Connected`.
- About 16 policy assignments per subscription (or at the management group), `Default` mode when `policy_mode = enforce`.
- Portal → **Policy** → **Compliance** fills in within about 30 minutes.

---

## Part C. Add or change an app

This is the everyday flow. Architects need Excel and Python, not Terraform.

**Add an app**

1. Create a branch: `git checkout -b add-billing`.
2. Add a row in **Apps** (for example `billing`, `dev`, `paas`, `postgresql`).
3. `python -m tools.lzconfig generate`. The new app gets the next free `/24`; existing apps keep theirs.
4. `git add config/ && git commit -m "Add billing-dev" && git push`, then open a pull request.
5. CI checks that the generated files match the workbook, runs the 120-app scale test, plans every app against mocks, lints and scans. Once Azure is connected, the **Plan** jobs show the real plan for `billing-dev` in the job summary.
6. A reviewer reads the JSON diff and the plan, then merges. The deploy workflow creates only `billing-dev`.

**Change an app** (for example `compute_size` small → medium): same steps; only that app is planned and deployed.

**Rules the converter enforces** (it stops with the row number if broken): app names of 2-12 lowercase letters/digits; `serverless` uses `cosmosdb` or `none` and cannot be public; `iaas`/`paas` use `sqlserver`, `postgresql` or `none`; prod `iaas`/`paas` rows need `instance_count` 2 or more; `spoke_size` cannot change once deployed; `app-env` pairs are unique.

**Give the app's identity access to its database** (once per app with Azure SQL or PostgreSQL). Azure creates these users with SQL, which Terraform cannot run. A member of the app's admin group connects from inside the network (a VPN or ExpressRoute into the hub, or a VM reached through Bastion) and runs:

- Azure SQL, in database `appdb` ([docs](https://learn.microsoft.com/azure/azure-sql/database/authentication-aad-service-principal-tutorial)):

  ```sql
  CREATE USER [id-<org>-<app>-<env>-<region>-app] FROM EXTERNAL PROVIDER;   -- -vmss for IaaS apps
  ALTER ROLE db_datareader ADD MEMBER [id-<org>-<app>-<env>-<region>-app];
  ALTER ROLE db_datawriter ADD MEMBER [id-<org>-<app>-<env>-<region>-app];
  ```

- PostgreSQL, in database `postgres` ([docs](https://learn.microsoft.com/azure/postgresql/flexible-server/how-to-manage-azure-ad-users)):

  ```sql
  select * from pgaadauth_create_principal('id-<org>-<app>-<env>-<region>-app', false, false);
  ```

Cosmos DB needs no step: Terraform grants the data role.

## Part D. Remove an app

Deleting a row never deletes Azure resources by itself.

1. Delete the row, run `generate`, open a pull request, merge. The app's tfvars file disappears; its IP range is marked `retired` in `config/ipam.lock.json` so no other app can take it.
2. **Actions** → **deploy** → **Run workflow** → in **destroy** type the key, for example `billing-dev` → **Run**. The job recovers the app's last settings from git history, waits for the environment's approval, and destroys it.
3. Free the range: `python -m tools.lzconfig release billing-dev`, commit, pull request, merge.

## Part E. Going live and growing

| Step | Why | How |
|---|---|---|
| Switch `cost_profile` to `production` | Central egress through Azure Firewall, Bastion for admin access, routes from every spoke to the firewall | Platform sheet → `generate` → pull request. The platform deploys first, then every app gets its route table |
| `policy_mode` from `audit-only` to `enforce` | Deny non-compliant deployments instead of only reporting them | After the Compliance page is clean |
| Use a management group | Policies apply to every current and future subscription, assigned once | Create it ([overview](https://learn.microsoft.com/azure/governance/management-groups/overview)), put its name in `management_group_id`, re-run bootstrap so the deploy identity gets rights there |
| HTTPS on Application Gateway | The listener is HTTP until the organisation provides a certificate | Store the certificate in the app's Key Vault and reference it from an HTTPS listener ([guide](https://learn.microsoft.com/azure/application-gateway/key-vault-certs)) |
| Own subscription for large apps | Separate quotas, billing and blast radius | Fill `subscription_id` for that row; register providers (A3) in the new subscription; re-run bootstrap so both identities get roles there |
| Beyond about 450 apps per hub | A VNet supports 500 peerings by default ([limits](https://learn.microsoft.com/azure/azure-resource-manager/management/azure-subscription-service-limits)) | Add a second hub per region, or manage peering with Azure Virtual Network Manager (up to 1,000) |

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `The workbook has problems` | A row breaks a rule | Read the listed sheet, row and reason; fix; run `generate` again |
| CI: `Generated files do not match` | Workbook changed without `generate`, or a JSON file was edited by hand | Run `python -m tools.lzconfig generate`, commit the result |
| `spoke_size changed from /24 to /23` | Resizing a live network is refused | Remove the app (Part D), then add it again with the new size |
| `MissingSubscriptionRegistration` | Provider not registered | A3 in that subscription |
| `encryptionAtHost ... feature is not enabled` | A4 skipped | A4, then re-run the deploy |
| Azure jobs skipped in CI | Repository variables not set | B8 |
| `AADSTS700213: No matching federated identity record` | Repository name, branch or environment does not match the trust | Re-run B6 with the exact `<owner>/<repo>`; deploy only from `main` into the four environments |
| `AuthorizationPermissionMismatch` on `init` | Data role not active yet, or missing | Wait five minutes; check B7's role assignment |
| `RequestDisallowedByPolicy` | Azure Policy blocked something non-compliant | The error names the policy; fix the resource, or switch to `audit-only` while investigating |
| App reachable only from inside the network | By design: public network access is off | Use `public_ingress = appgw-waf`, or connect through the hub (VPN/ExpressRoute) |
| Key Vault: `ForbiddenByConnection` from your laptop | Public access is off by design | Read secrets from inside the network, or temporarily allow your IP in the portal and remove it afterwards |

## Clean up

Destroy apps first, then the platform, then the bootstrap.

```bash
# Uses $RG and $SA from B7 (set them again if this is a new terminal).
# 1. Each app (repeat per key, or use Part D for apps already removed from the workbook).
#    IaaS apps also need: -var="ssh_public_key=$(cat ~/.ssh/lz_breakglass.pub)"
cd application
terraform init -reconfigure -backend-config="resource_group_name=$RG" -backend-config="storage_account_name=$SA" \
  -backend-config="container_name=tfstate" -backend-config="key=apps/<app>-<env>.tfstate" -backend-config="use_azuread_auth=true"
terraform destroy -var-file=../config/generated/apps/<app>-<env>.tfvars.json
cd ..

# 2. Platform
cd platform
terraform init -reconfigure -backend-config="resource_group_name=$RG" -backend-config="storage_account_name=$SA" \
  -backend-config="container_name=tfstate" -backend-config="key=platform.tfstate" -backend-config="use_azuread_auth=true"
terraform destroy -var-file=../config/generated/platform.tfvars.json
cd ..

# 3. Bootstrap: the state storage account is protected by prevent_destroy, so delete its group directly.
az group delete --name "$RG"
```

Running these from your computer needs the same rights as the deploy identity (you are Owner) and a Storage Blob Data Contributor role on the state account (B7). Key Vaults stay soft-deleted for 7 (dev/test) or 90 (prod) days and cannot be purged early because purge protection is on; their names stay reserved until then.
