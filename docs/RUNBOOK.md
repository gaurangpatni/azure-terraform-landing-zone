# Runbook: deploy the landing zone from scratch

> **Status of this runbook.** It has **not** been run by this repository's CI. CI only checks the code (format, validate, unit tests, lint, security scan) and never logs in to Azure. Follow the steps carefully, read the expected result after each one, and use the troubleshooting table at the end if something differs.

Everything runs in **Azure Cloud Shell** (Bash) in your browser. You do not need to install anything on your computer.

## Contents

- [Before you start](#before-you-start)
- [Step 1. Open Cloud Shell and pick the subscription](#step-1-open-cloud-shell-and-pick-the-subscription)
- [Step 2. Create a safety budget alert](#step-2-create-a-safety-budget-alert)
- [Step 3. Register resource providers](#step-3-register-resource-providers)
- [Step 4. Create the Terraform state storage](#step-4-create-the-terraform-state-storage)
- [Step 5. Get the code and check Terraform](#step-5-get-the-code-and-check-terraform)
- [Step 6. Deploy the platform root](#step-6-deploy-the-platform-root)
- [Step 7. Deploy dev](#step-7-deploy-dev)
- [Step 8. Verify](#step-8-verify)
- [Step 9. Create the GitHub OIDC identities](#step-9-create-the-github-oidc-identities)
- [Step 10. Configure the GitHub repository](#step-10-configure-the-github-repository)
- [Step 11. Promote to prod with an approval](#step-11-promote-to-prod-with-an-approval)
- [Step 12. Tear everything down](#step-12-tear-everything-down)
- [Troubleshooting](#troubleshooting)

## Before you start

**You need**

| What | Why |
|---|---|
| An Azure subscription where you have the **Owner** role | You create role assignments and policy assignments. Contributor alone is not enough. |
| Permission to create **app registrations** in Microsoft Entra ID | For passwordless GitHub sign-in (step 9). In many tenants every user can; if not, ask an admin. |
| A **GitHub account** with your own copy of this repository (fork, or a new repo with these files) | The workflows run there. Use a **public** repo: required reviewers on environments are free for public repos. |
| An email address | For budget alerts. |

**Cost warning.** This deploys real, billed resources. With the defaults (`enable_firewall = false`, `enable_bastion = false`) the main hourly costs are the three **private endpoints** (one per Key Vault) and **Log Analytics** ingestion. Virtual networks, peering at low traffic, NSGs, policy assignments and budgets cost little or nothing. **Azure Firewall and Azure Bastion are billed per hour while they exist**, even with no traffic; leave them off unless you need them. Check current prices for your region in the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/). Run [step 12](#step-12-tear-everything-down) when you are done.

**Time:** about 60-90 minutes the first time.

**Conventions in this guide**

- Lines that start with `#` inside a code block are comments; you do not need to type them.
- Replace values in `<angle brackets>` with your own.
- Each step shows **What**, **Why**, the **Command**, and the **Expected result**.

---

## Step 1. Open Cloud Shell and pick the subscription

**What.** Open a Bash Cloud Shell and make sure commands target the right subscription.

**Why.** Cloud Shell is already signed in as you and has `az`, `terraform`, `git` and `gh` installed. Picking the subscription first avoids deploying into the wrong one.

**Command.**

1. Go to <https://shell.azure.com> and choose **Bash**. If asked about storage, choose **No storage account required** (or accept the default).
2. Run:

```bash
az account show --query "{name:name, id:id, tenant:tenantId, user:user.name}" -o table
az account list --query "[].{name:name, id:id, isDefault:isDefault}" -o table
```

3. If the default is not the subscription you want:

```bash
az account set --subscription "<subscription-id>"
```

4. Save the values you will reuse into a small file, so you can reload them if Cloud Shell times out:

```bash
cat > ~/lz.env <<EOF
export LOCATION=eastus2
export SUB_ID=$(az account show --query id -o tsv)
export TENANT_ID=$(az account show --query tenantId -o tsv)
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
export STATE_RG=rg-tfstate-eus2
export STATE_SA=sttfstate$(az account show --query id -o tsv | tr -d '-' | cut -c1-12)
export STATE_CONTAINER=tfstate
export ALERT_EMAIL=<your-email@example.com>
export GH_REPO=<your-github-user>/azure-terraform-landing-zone
EOF
nano ~/lz.env      # fix ALERT_EMAIL and GH_REPO, then Ctrl+O, Enter, Ctrl+X
source ~/lz.env
```

**Expected result.** `az account show` prints one row with your subscription name and ID. `echo $STATE_SA` prints a name like `sttfstate1a2b3c4d5e6f` (lowercase letters and digits, 21 characters).

> If Cloud Shell disconnects later, run `source ~/lz.env` before continuing.

---

## Step 2. Create a safety budget alert

**What.** A monthly budget on the subscription that emails you when actual spend passes 80 % of a small amount.

**Why.** It is the first thing to create so that any mistake later is noticed quickly. The landing zone creates its own budget in step 6; this one also covers the time before that and stays until teardown.

**Command.**

```bash
source ~/lz.env
START=$(date -u +%Y-%m-01T00:00:00Z)
az rest --method put \
  --url "https://management.azure.com/subscriptions/${SUB_ID}/providers/Microsoft.Consumption/budgets/bootstrap-budget?api-version=2023-05-01" \
  --body "{\"properties\":{\"category\":\"Cost\",\"amount\":20,\"timeGrain\":\"Monthly\",\"timePeriod\":{\"startDate\":\"${START}\"},\"notifications\":{\"actual80\":{\"enabled\":true,\"operator\":\"GreaterThanOrEqualTo\",\"threshold\":80,\"thresholdType\":\"Actual\",\"contactEmails\":[\"${ALERT_EMAIL}\"]}}}}"
```

Change `"amount":20` to a value that makes sense for you, in your billing currency.

**Expected result.** JSON output that contains `"name": "bootstrap-budget"` and `"amount": 20.0`. You can also see it in the portal under **Cost Management > Budgets**.

---

## Step 3. Register resource providers

**What.** Turn on the Azure services this code uses, once per subscription.

**Why.** The Terraform provider is set to `resource_provider_registrations = "none"` so the read-only CI identity does not need registration rights. Registration is therefore a one-time admin step.

**Command.**

```bash
for rp in Microsoft.Network Microsoft.KeyVault Microsoft.OperationalInsights \
          Microsoft.Insights Microsoft.Storage Microsoft.Consumption \
          Microsoft.PolicyInsights Microsoft.ManagedIdentity; do
  az provider register --namespace "$rp"
done

# Wait until all show "Registered" (can take a few minutes):
for rp in Microsoft.Network Microsoft.KeyVault Microsoft.OperationalInsights \
          Microsoft.Insights Microsoft.Storage Microsoft.Consumption \
          Microsoft.PolicyInsights Microsoft.ManagedIdentity; do
  echo "$rp: $(az provider show --namespace "$rp" --query registrationState -o tsv)"
done
```

**Expected result.** Every line ends in `Registered`. If some say `Registering`, wait a minute and run the second loop again.

---

## Step 4. Create the Terraform state storage

**What.** A resource group, a storage account and a container that hold Terraform state.

**Why.** State must live outside the configuration it describes, be shared between you and CI, and be locked during runs. See [ADR 0005](adr/0005-remote-state-azure-storage.md).

**Command.**

```bash
source ~/lz.env

# 1. Resource group, with the four tags the landing zone requires
az group create --name "$STATE_RG" --location "$LOCATION" \
  --tags owner=platform-team environment=platform cost-centre=CC-0000 data-classification=internal

# 2. Storage account: no public blob access, no shared keys, TLS 1.2, zone-redundant
az storage account create --name "$STATE_SA" --resource-group "$STATE_RG" \
  --location "$LOCATION" --sku Standard_ZRS --kind StorageV2 \
  --min-tls-version TLS1_2 --https-only true \
  --allow-blob-public-access false --allow-shared-key-access false

# 3. Versioning and soft delete, so a damaged or deleted state file can be recovered
az storage account blob-service-properties update \
  --account-name "$STATE_SA" --resource-group "$STATE_RG" \
  --enable-versioning true \
  --enable-delete-retention true --delete-retention-days 30 \
  --enable-container-delete-retention true --container-delete-retention-days 30

# 4. Container (created through the management API, so no data-plane key is needed)
az storage container-rm create --name "$STATE_CONTAINER" \
  --storage-account "$STATE_SA" --resource-group "$STATE_RG"

# 5. Give yourself data access to the container (Terraform uses Entra ID, not keys)
SA_ID=$(az storage account show --name "$STATE_SA" --resource-group "$STATE_RG" --query id -o tsv)
echo "export SA_ID=$SA_ID" >> ~/lz.env
ME=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --assignee-object-id "$ME" --assignee-principal-type User \
  --role "Storage Blob Data Contributor" \
  --scope "$SA_ID/blobServices/default/containers/$STATE_CONTAINER"
```

**Expected result.**

- Command 1 prints JSON with `"provisioningState": "Succeeded"`.
- Command 2 prints JSON with `"allowBlobPublicAccess": false` and `"allowSharedKeyAccess": false`.
- Command 3 prints JSON with `"isVersioningEnabled": true`.
- Command 4 prints JSON with `"name": "tfstate"`.
- Command 5 prints a role assignment with `"roleDefinitionName": "Storage Blob Data Contributor"` (or a `roleDefinitionId`).

Role assignments can take up to 5 minutes to take effect. Wait a few minutes before step 6.

---

## Step 5. Get the code and check Terraform

**What.** Clone your copy of the repository and make sure Terraform is new enough.

**Why.** The code needs Terraform 1.9 or newer (it uses `terraform test` mocks and cross-variable validation). CI uses 1.17.3.

**Command.**

```bash
source ~/lz.env
cd ~
git clone "https://github.com/${GH_REPO}.git"
cd azure-terraform-landing-zone
terraform version
```

If `terraform version` shows a version below 1.9.0, install a newer one into your home folder:

```bash
TF_VERSION=1.17.3
curl -sSLo /tmp/terraform.zip "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip"
mkdir -p ~/bin && unzip -o /tmp/terraform.zip -d ~/bin
export PATH="$HOME/bin:$PATH"
echo 'export PATH="$HOME/bin:$PATH"' >> ~/lz.env
terraform version
```

**Expected result.** `Terraform v1.9.0` or newer. A note that a newer version is available is fine.

---

## Step 6. Deploy the platform root

**What.** Create the shared part: hub VNet, private DNS zone, Log Analytics, the platform Key Vault, Azure Policy assignments and the landing zone budget.

**Why.** dev and prod look up the hub, the DNS zone and the workspace by name, so platform comes first.

**Command.**

```bash
source ~/lz.env
cd ~/azure-terraform-landing-zone/envs/platform

# 1. Your values (owner, cost centre, budget emails)
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars     # set owner, cost_centre (e.g. CC-1042), budget_contact_emails

# 2. Connect to the remote state
terraform init \
  -backend-config="resource_group_name=${STATE_RG}" \
  -backend-config="storage_account_name=${STATE_SA}" \
  -backend-config="container_name=${STATE_CONTAINER}" \
  -backend-config="key=platform.tfstate"

# 3. Review the plan, then apply exactly that plan
terraform plan -out=tfplan
terraform apply tfplan
```

**Expected result.**

- `init` ends with `Terraform has been successfully initialized!` and creates `.terraform.lock.hcl`.
- `plan` ends with `Plan: 23 to add, 0 to change, 0 to destroy.` (23 with the defaults; more if you turned on the firewall or Bastion).
- `apply` takes about 5-10 minutes and ends with `Apply complete! Resources: 23 added, 0 changed, 0 destroyed.` followed by the outputs (`hub_virtual_network_id`, `log_analytics_workspace_id`, `platform_key_vault_uri`, ...).

---

## Step 7. Deploy dev

**What.** Create the dev spoke VNet, its peering to the hub, NSGs and the dev Key Vault with a private endpoint.

**Why.** This is the first application landing zone. prod is the same code with larger address ranges.

**Command.**

```bash
source ~/lz.env
cd ~/azure-terraform-landing-zone/envs/dev
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars     # set owner and cost_centre

terraform init \
  -backend-config="resource_group_name=${STATE_RG}" \
  -backend-config="storage_account_name=${STATE_SA}" \
  -backend-config="container_name=${STATE_CONTAINER}" \
  -backend-config="key=dev.tfstate"

terraform plan -out=tfplan
terraform apply tfplan
```

**Expected result.** `Plan: 19 to add, 0 to change, 0 to destroy.` and then `Apply complete! Resources: 19 added, 0 changed, 0 destroyed.`

---

## Step 8. Verify

**What.** Check that what was built matches the design.

**Why.** "Apply complete" only means Azure accepted the requests. These checks confirm the security and network settings.

**Command and expected result.**

```bash
# Peering is connected in both directions
az network vnet peering list --resource-group rg-lz-dev-eus2-network \
  --vnet-name vnet-lz-dev-eus2-001 --query "[].{name:name, state:peeringState}" -o table
```

Expected: one row, `peer-vnet-lz-dev-eus2-001-to-hub`, state `Connected`.

```bash
# Key Vault: RBAC mode, purge protection, no public access
KV=$(az keyvault list --resource-group rg-lz-dev-eus2-security --query "[0].name" -o tsv)
az keyvault show --name "$KV" --query "{rbac:properties.enableRbacAuthorization, purgeProtection:properties.enablePurgeProtection, publicAccess:properties.publicNetworkAccess}" -o table
```

Expected: `True`, `True`, `Disabled`.

```bash
# Every resource group carries the four business tags
az group list --query "[?starts_with(name,'rg-lz-')].{name:name, owner:tags.owner, env:tags.environment, cc:tags.\"cost-centre\", class:tags.\"data-classification\"}" -o table
```

Expected: five resource groups (three platform, two dev), no empty columns.

```bash
# Azure Policy blocks a resource group in a region that is not allowed
az group create --name rg-policy-test --location westus
```

Expected: an error that contains `RequestDisallowedByPolicy`. Nothing is created. This is the guardrail working.

```bash
# Activity Log reaches Log Analytics (allow 10-15 minutes after apply)
WS_ID=$(az monitor log-analytics workspace show --resource-group rg-lz-platform-eus2-management \
  --workspace-name log-lz-platform-eus2-001 --query customerId -o tsv)
az monitor log-analytics query --workspace "$WS_ID" \
  --analytics-query "AzureActivity | summarize count() by OperationNameValue | top 5 by count_" -o table
```

Expected: a table of recent operations (for example `MICROSOFT.NETWORK/VIRTUALNETWORKS/WRITE`). An empty result in the first minutes is normal. If the `log-analytics` CLI extension is not installed, `az` asks to install it; answer `Y`.

---

## Step 9. Create the GitHub OIDC identities

**What.** Two Entra ID app registrations that GitHub Actions can sign in as, without any secret:

- `gh-lz-plan`: **Reader** on the subscription plus write access to the state container (plans take a lock). Used on pull requests and on `main`.
- `gh-lz-deploy`: **Contributor** and **Resource Policy Contributor** on the subscription plus state access. Used only inside GitHub environments, after approval.

**Why.** Separate read and write identities, and no long-lived credentials. See [ADR 0002](adr/0002-github-oidc-instead-of-secrets.md). Contributor is scoped to the subscription because Terraform creates the resource groups itself; Contributor cannot assign roles or policies, which is why the policy role is added separately.

**Command.**

```bash
source ~/lz.env

# 1. App registrations and their service principals
PLAN_APP_ID=$(az ad app create --display-name gh-lz-plan --query appId -o tsv)
DEPLOY_APP_ID=$(az ad app create --display-name gh-lz-deploy --query appId -o tsv)
PLAN_SP_ID=$(az ad sp create --id "$PLAN_APP_ID" --query id -o tsv)
DEPLOY_SP_ID=$(az ad sp create --id "$DEPLOY_APP_ID" --query id -o tsv)
cat >> ~/lz.env <<EOF
export PLAN_APP_ID=$PLAN_APP_ID
export DEPLOY_APP_ID=$DEPLOY_APP_ID
export PLAN_SP_ID=$PLAN_SP_ID
export DEPLOY_SP_ID=$DEPLOY_SP_ID
EOF

# 2. Federated credentials: which GitHub tokens each app trusts
fic() {  # app-id, credential-name, subject
  az ad app federated-credential create --id "$1" --parameters "{\"name\":\"$2\",\"issuer\":\"https://token.actions.githubusercontent.com\",\"subject\":\"$3\",\"audiences\":[\"api://AzureADTokenExchange\"]}"
}
fic "$PLAN_APP_ID"   gh-pull-request "repo:${GH_REPO}:pull_request"
fic "$PLAN_APP_ID"   gh-main         "repo:${GH_REPO}:ref:refs/heads/main"
fic "$DEPLOY_APP_ID" gh-env-platform "repo:${GH_REPO}:environment:platform"
fic "$DEPLOY_APP_ID" gh-env-dev      "repo:${GH_REPO}:environment:dev"
fic "$DEPLOY_APP_ID" gh-env-prod     "repo:${GH_REPO}:environment:prod"

# 3. Role assignments (least privilege, scoped)
STATE_SCOPE="$SA_ID/blobServices/default/containers/$STATE_CONTAINER"
az role assignment create --assignee-object-id "$PLAN_SP_ID" --assignee-principal-type ServicePrincipal \
  --role Reader --scope "/subscriptions/$SUB_ID"
az role assignment create --assignee-object-id "$PLAN_SP_ID" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" --scope "$STATE_SCOPE"
az role assignment create --assignee-object-id "$DEPLOY_SP_ID" --assignee-principal-type ServicePrincipal \
  --role Contributor --scope "/subscriptions/$SUB_ID"
az role assignment create --assignee-object-id "$DEPLOY_SP_ID" --assignee-principal-type ServicePrincipal \
  --role "Resource Policy Contributor" --scope "/subscriptions/$SUB_ID"
az role assignment create --assignee-object-id "$DEPLOY_SP_ID" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" --scope "$STATE_SCOPE"
```

**Expected result.**

- Step 1: no output (values are saved). `echo $PLAN_APP_ID` prints a GUID.
- Step 2: five JSON objects, each with `"issuer": "https://token.actions.githubusercontent.com"` and the subject you passed.
- Step 3: five role assignments. Check with:

```bash
az role assignment list --all --assignee "$PLAN_APP_ID" --query "[].{role:roleDefinitionName, scope:scope}" -o table
az role assignment list --all --assignee "$DEPLOY_APP_ID" --query "[].{role:roleDefinitionName, scope:scope}" -o table
```

Expected: 2 rows for plan (Reader, Storage Blob Data Contributor), 3 rows for deploy.

---

## Step 10. Configure the GitHub repository

**What.** Store the IDs as repository variables, create the `platform`, `dev` and `prod` environments, and require a reviewer for `platform` and `prod`.

**Why.** Once `AZURE_CLIENT_ID` is set, the `plan` job in `terraform.yml` stops being skipped and posts a plan on every pull request. Environment-level `AZURE_CLIENT_ID` overrides the repository value, so jobs inside an environment use the deploy identity.

> Do this after steps 6 and 7. The dev and prod plans read platform resources, so they fail if platform does not exist yet.

**Command.**

```bash
source ~/lz.env

# 1. Sign in to GitHub from Cloud Shell (choose GitHub.com, HTTPS, login with a web browser)
gh auth login

# 2. Repository variables (identifiers, not secrets)
gh variable set AZURE_CLIENT_ID         --repo "$GH_REPO" --body "$PLAN_APP_ID"
gh variable set AZURE_TENANT_ID         --repo "$GH_REPO" --body "$TENANT_ID"
gh variable set AZURE_SUBSCRIPTION_ID   --repo "$GH_REPO" --body "$SUB_ID"
gh variable set TFSTATE_RESOURCE_GROUP  --repo "$GH_REPO" --body "$STATE_RG"
gh variable set TFSTATE_STORAGE_ACCOUNT --repo "$GH_REPO" --body "$STATE_SA"
gh variable set TFSTATE_CONTAINER       --repo "$GH_REPO" --body "$STATE_CONTAINER"
gh variable set LZ_OWNER                --repo "$GH_REPO" --body "platform-team"
gh variable set LZ_COST_CENTRE          --repo "$GH_REPO" --body "CC-1042"
gh variable set LZ_BUDGET_EMAILS        --repo "$GH_REPO" --body "[\"${ALERT_EMAIL}\"]"

# 3. Environments. platform and prod need your approval; dev does not.
MY_GH_ID=$(gh api user --jq .id)
for env in platform dev prod; do
  if [ "$env" = "dev" ]; then
    REVIEWERS='[]'
  else
    REVIEWERS="[{\"type\":\"User\",\"id\":${MY_GH_ID}}]"
  fi
  gh api --method PUT "repos/${GH_REPO}/environments/${env}" --input - <<EOF
{"reviewers": ${REVIEWERS}, "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
EOF
  gh api --method POST "repos/${GH_REPO}/environments/${env}/deployment-branch-policies" -f name=main -f type=branch
  gh variable set AZURE_CLIENT_ID --repo "$GH_REPO" --env "$env" --body "$DEPLOY_APP_ID"
done
```

```bash
# 4. Commit provider lock files for the three roots, so CI and deploys use the
#    same provider build on every platform
gh auth setup-git
git config --global user.name  "$(gh api user --jq .login)"
git config --global user.email "$(gh api user --jq .id)+$(gh api user --jq .login)@users.noreply.github.com"
cd ~/azure-terraform-landing-zone
for root in platform dev prod; do
  (cd envs/$root && terraform init -backend=false -input=false >/dev/null && \
   terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64)
done
git add envs/*/.terraform.lock.hcl
git commit -m "Lock provider versions for env roots"
git push
```

Optionally protect `main` so nothing merges without green checks: **Settings > Branches > Add branch ruleset**, target `main`, enable **Require a pull request before merging** and **Require status checks to pass**, and add the `terraform` checks.

**Expected result.**

- `gh variable list --repo "$GH_REPO"` shows the nine variables.
- **Settings > Environments** shows `platform`, `dev`, `prod`; `platform` and `prod` list you as a required reviewer and allow only `main`.
- Open a small pull request (for example, edit a comment in `envs/dev/main.tf`). The `terraform` workflow runs all jobs, and the **Plan** jobs add a comment per root such as `Terraform plan: dev` with `No changes. Your infrastructure matches the configuration.`

---

## Step 11. Promote to prod with an approval

**What.** Deploy prod through `deploy.yml`, with a human approval between plan and apply.

**Why.** Production changes should be reviewed and applied by the pipeline, not from a laptop. The approval step pauses the job until a required reviewer approves, and apply uses the exact plan file the reviewer saw.

**Command.**

```bash
source ~/lz.env
gh workflow run deploy.yml --repo "$GH_REPO" --ref main -f root=prod
gh run list --repo "$GH_REPO" --workflow deploy.yml --limit 1
```

Then in the browser: **Actions > deploy > (the new run)**.

1. Wait for **Plan prod** to finish. Open its summary and read the plan (expect `Plan: 19 to add`).
2. **Apply prod** shows *Waiting for review*. Click **Review deployments**, tick `prod`, **Approve and deploy**.

**Expected result.** **Apply prod** ends with `Apply complete! Resources: 19 added, 0 changed, 0 destroyed.` Running the step 8 checks with `prod` instead of `dev` in the names gives the same results.

Later changes follow the same path: pull request, plan comment, review, merge, then run `deploy.yml` for each root.

---

## Step 12. Tear everything down

**What.** Remove everything this runbook created.

**Why.** To stop all charges. Destroy in reverse order: prod and dev first (they hold peerings inside the platform hub), platform last.

**Command.**

```bash
source ~/lz.env
cd ~/azure-terraform-landing-zone

# 1. Destroy the roots, in this order. Type "yes" at each prompt.
for root in prod dev platform; do
  cd ~/azure-terraform-landing-zone/envs/$root
  [ -f terraform.tfvars ] || cp terraform.tfvars.example terraform.tfvars
  terraform init -reconfigure \
    -backend-config="resource_group_name=${STATE_RG}" \
    -backend-config="storage_account_name=${STATE_SA}" \
    -backend-config="container_name=${STATE_CONTAINER}" \
    -backend-config="key=${root}.tfstate"
  terraform destroy
done
cd ~
```

Expected: each ends with `Destroy complete! Resources: N destroyed.` (19, 19, 23).

```bash
# 2. Role assignments, then the app registrations
for sp in "$PLAN_SP_ID" "$DEPLOY_SP_ID"; do
  az role assignment list --all --assignee "$sp" --query "[].id" -o tsv \
    | xargs -r -n1 az role assignment delete --ids
done
az ad app delete --id "$PLAN_APP_ID"
az ad app delete --id "$DEPLOY_APP_ID"

# 3. State storage and the bootstrap budget
az group delete --name "$STATE_RG" --yes
az rest --method delete \
  --url "https://management.azure.com/subscriptions/${SUB_ID}/providers/Microsoft.Consumption/budgets/bootstrap-budget?api-version=2023-05-01"

# 4. GitHub: stop the plan job from running against a deleted subscription
for v in AZURE_CLIENT_ID AZURE_TENANT_ID AZURE_SUBSCRIPTION_ID TFSTATE_RESOURCE_GROUP \
         TFSTATE_STORAGE_ACCOUNT TFSTATE_CONTAINER LZ_OWNER LZ_COST_CENTRE LZ_BUDGET_EMAILS; do
  gh variable delete "$v" --repo "$GH_REPO"
done
for env in platform dev prod; do gh api --method DELETE "repos/${GH_REPO}/environments/${env}"; done
```

**Expected result.**

- `az group list --query "[?starts_with(name,'rg-lz-') || name=='rg-tfstate-eus2'].name" -o tsv` prints nothing (deletion can take a few minutes).
- `gh variable list --repo "$GH_REPO"` prints nothing. The next `terraform` workflow run shows the plan job as skipped and stays green.

**Things that stay behind, on purpose**

- **Soft-deleted Key Vaults.** Purge protection keeps each deleted vault recoverable for its retention period (7 days for dev, 90 for platform and prod). They are not billed, but the names stay reserved. `az keyvault list-deleted -o table` shows them.
- **NetworkWatcherRG.** Azure creates this resource group automatically when the first VNet appears in a region. It is not managed by this code. Delete it with `az group delete --name NetworkWatcherRG --yes` if you do not use it.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `terraform init`: `Error: Failed to get existing workspaces ... AuthorizationPermissionMismatch` (403) | Your user (or the CI identity) has no data role on the state container, or the role assignment has not propagated yet. | Check the role from step 4 (or step 9 for CI). Wait 5 minutes and retry. |
| `terraform init`: `Key based authentication is not permitted on this storage account` | The backend tried to use account keys. | Make sure `backend.tf` still has `use_azuread_auth = true` and that you passed the backend config with `-backend-config`. |
| `Error acquiring the state lock` / `state blob is already locked` | Another plan or apply is running, or a previous run was cancelled. | Wait for the other run. If you are sure nothing is running: `terraform force-unlock <LOCK_ID>` with the ID from the message. |
| dev or prod plan: `Error: ... virtual network "vnet-lz-platform-eus2-001" ... was not found` | The platform root is not applied, or `workload`/`location` differ between roots. | Apply `envs/platform` first (step 6). Use the same `workload` and `location` values in every root. |
| `RequestDisallowedByPolicy` during apply | A resource breaks one of the policy assignments (region, tags, public IP on NIC). | Read the policy name in the message. Fix the code, or set `policy_enforce = false` in `envs/platform` temporarily to switch to report-only. |
| `MissingSubscriptionRegistration` / `The subscription is not registered to use namespace` | A resource provider is not registered. | Run step 3 again for the namespace in the message. |
| `VaultAlreadyExists` / `vault name is already in use` | A soft-deleted vault with the same name exists (from an earlier deploy). | `az keyvault list-deleted -o table`, then `az keyvault recover --name <name>` and import it, or wait for the retention period to end. Names include a hash of the subscription ID, so another subscription avoids the clash. |
| GitHub: `AADSTS700213: No matching federated identity record found for presented assertion subject` | The token subject does not match any federated credential (wrong repo name, branch, or environment name). | Compare the subject in the error with step 9. Repository and environment names are case-sensitive. |
| GitHub: plan job is always *skipped* | `AZURE_CLIENT_ID` repository variable is empty, or the PR comes from a fork. | `gh variable list --repo "$GH_REPO"`. Fork PRs are skipped by design. |
| GitHub: `Resource not accessible by integration` when posting the PR comment | Workflow permissions are restricted at org or repo level. | **Settings > Actions > General > Workflow permissions**: allow the job's `pull-requests: write`, or check organization policy. |
| GitHub plan fails with `Error: building account: ... ARM_SUBSCRIPTION_ID` or `subscription ID could not be determined` | `AZURE_SUBSCRIPTION_ID` variable missing. | Set it (step 10). |
| GitHub plan fails: `Variables not allowed` / `Invalid value for input variable budget_contact_emails` | `LZ_BUDGET_EMAILS` is not a valid HCL list. | It must look like `["you@example.com"]`, including brackets and double quotes. |
| Plan or apply hangs or returns 403 when reading a Key Vault from a GitHub-hosted runner | The vault has public network access disabled; some provider calls reach the vault's data plane. | Expected limitation of hosted runners. Use a self-hosted runner inside the VNet, or temporarily add the runner IP to `allowed_ip_ranges`. See the README "Limitations". |
| `az ad app create`: `Insufficient privileges to complete the operation` | Your tenant does not let users create app registrations. | Ask an Entra ID admin for the Application Developer role, or to create the apps for you. |
