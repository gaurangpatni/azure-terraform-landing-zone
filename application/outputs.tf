output "resource_group_name" {
  description = "The app's resource group."
  value       = azurerm_resource_group.this.name
}

output "virtual_network_id" {
  description = "The app's spoke VNet."
  value       = module.spoke.virtual_network_id
}

output "summary" {
  description = "What was deployed, for the pipeline log and the tests."
  value = {
    pattern            = local.pattern
    database           = var.app.database
    public_ingress     = local.public
    zones              = local.zones
    routed_to_firewall = local.production
    team_role          = azurerm_role_assignment.team.role_definition_name
    nsg_rules          = module.spoke.nsg_rule_keys
    compute_modules    = length(module.iaas) + length(module.paas) + length(module.serverless)
    database_modules   = length(module.database)
    ingress_modules    = length(module.ingress)
  }
}

output "endpoints" {
  description = "Where the app can be reached."
  value = {
    public_ip = local.public ? module.ingress[0].public_ip_address : null
    internal  = local.pattern == "iaas" ? module.iaas[0].internal_endpoints : null
    web       = local.pattern == "paas" ? module.paas[0].web_hostname : null
    functions = local.pattern == "serverless" ? module.serverless[0].function_hostname : null
    key_vault = azurerm_key_vault.this.vault_uri
    database  = local.database_endpoint
  }
}
