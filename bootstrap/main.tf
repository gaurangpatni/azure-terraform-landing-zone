# One-time setup, run once by an admin from their own machine (runbook Part B).
# Creates what the pipeline needs before it can run on its own:
#   - a storage account for Terraform state (Entra ID sign-in only, versioned)
#   - two managed identities GitHub Actions signs in as, with no secrets:
#       plan   - read-only, used on pull requests
#       deploy - makes changes, used only from approved GitHub environments
#
# Settings come from the same generated file the platform uses, so the
# workbook stays the single source of truth.

locals {
  config        = jsondecode(file(var.config_file))
  subscriptions = toset(concat([local.config.platform_subscription_id], local.config.app_subscription_ids))
  use_mg        = local.config.management_group_id != ""
  scopes = local.use_mg ? toset(["/providers/Microsoft.Management/managementGroups/${local.config.management_group_id}"]) : toset(
    [for s in local.subscriptions : "/subscriptions/${s}"]
  )
  tags = merge(local.config.tags, { managed-by = "terraform-bootstrap" })

  github_issuer = "https://token.actions.githubusercontent.com"

  # Federated credential subjects: who may sign in as which identity.
  subjects = merge(
    {
      "plan-pr"   = { identity = "plan", subject = "repo:${var.github_repository}:pull_request" }
      "plan-main" = { identity = "plan", subject = "repo:${var.github_repository}:ref:refs/heads/main" }
    },
    { for env in var.github_environments : "deploy-${env}" => {
      identity = "deploy"
      subject  = "repo:${var.github_repository}:environment:${env}"
    } }
  )

  # Deploy identity: create resources, assign Azure Policy, and grant roles,
  # but never the three roles that could hand out more access
  # (Owner, User Access Administrator, Role Based Access Control Administrator).
  # Same condition as Microsoft's example "Allow most roles, but don't allow
  # others to assign roles" (learn.microsoft.com, delegate role assignments).
  privileged_roles = "8e3af657-a8ff-443c-a75c-2fe8c4bcb635, 18d7d88d-d35e-4fb5-a5c3-7773c20a72d9, f58310d9-a9f6-439a-9e8d-f62e7b41a168"
  rbac_condition   = <<-EOT
    ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {${local.privileged_roles}}))
    AND
    ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {${local.privileged_roles}}))
  EOT

  # scope x role, flattened into one map for for_each.
  deploy_roles = ["Contributor", "Resource Policy Contributor", "Role Based Access Control Administrator"]
  deploy_assignments = {
    for pair in setproduct(local.scopes, local.deploy_roles) : "${pair[0]}|${pair[1]}" => {
      scope = pair[0]
      role  = pair[1]
    }
  }
}

module "names" {
  source = "../modules/naming"

  org_prefix      = local.config.org_prefix
  app             = "tfstate"
  environment     = "platform"
  location        = local.config.location
  subscription_id = local.config.platform_subscription_id
}

resource "azurerm_resource_group" "this" {
  name     = module.names.names.resource_group
  location = local.config.location
  tags     = local.tags
}

# ---------- State storage ----------

resource "azurerm_storage_account" "state" {
  name                            = module.names.names.storage_account
  location                        = local.config.location
  resource_group_name             = azurerm_resource_group.this.name
  account_tier                    = "Standard"
  account_replication_type        = "GZRS"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false
  local_user_enabled              = false
  # GitHub-hosted runners have no fixed IPs, so the endpoint stays reachable;
  # access needs an Entra ID token with a data role (no keys exist).
  public_network_access_enabled = true
  tags                          = local.tags

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 30
    }
    container_delete_retention_policy {
      days = 30
    }
  }

  lifecycle {
    prevent_destroy = true
  }

  #checkov:skip=CKV_AZURE_59:GitHub-hosted runners have no fixed IPs. Keys are off, so access needs an Entra ID token plus a data role.
  #checkov:skip=CKV2_AZURE_33:Same reason: a private endpoint would need self-hosted runners inside the network.
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys. A customer-managed key would need a Key Vault before the state store exists.
  #checkov:skip=CKV_AZURE_33:Classic queue logging does not apply; the queue service is not used.
}

resource "azurerm_storage_container" "state" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"

  #checkov:skip=CKV2_AZURE_21:Classic Storage Analytics logging. Access is recorded in the activity log and blob versions keep every state change.
}

# ---------- Identities for GitHub Actions (OIDC, no secrets) ----------

resource "azurerm_user_assigned_identity" "this" {
  for_each = toset(["plan", "deploy"])

  name                = "${module.names.names.identity_prefix}-github-${each.key}"
  location            = local.config.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "this" {
  for_each = local.subjects

  name                      = each.key
  user_assigned_identity_id = azurerm_user_assigned_identity.this[each.value.identity].id
  issuer                    = local.github_issuer
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = each.value.subject
}

# Plan identity: read everything, write only the state lock.
resource "azurerm_role_assignment" "plan_reader" {
  for_each = local.scopes

  scope                = each.value
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.this["plan"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "state" {
  for_each = toset(["plan", "deploy"])

  scope                = azurerm_storage_container.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.this[each.key].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "deploy" {
  for_each = local.deploy_assignments

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.this["deploy"].principal_id
  principal_type       = "ServicePrincipal"
  condition            = each.value.role == "Role Based Access Control Administrator" ? trimspace(local.rbac_condition) : null
  condition_version    = each.value.role == "Role Based Access Control Administrator" ? "2.0" : null
}
