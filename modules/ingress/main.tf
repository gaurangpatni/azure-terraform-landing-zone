# Public entry point for an app: Application Gateway v2 with a Web Application
# Firewall policy in Prevention mode (OWASP core rule set 3.2).
#
# The listener is HTTP on port 80 so the landing zone deploys without a
# certificate. Before real users arrive, add an HTTPS listener with a
# certificate from Key Vault (see the runbook, "Going live").

locals {
  pool     = "backend"
  settings = "backend-settings"
}

resource "azurerm_public_ip" "this" {
  name                = "${var.names.public_ip_prefix}-agw"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = var.zones
  tags                = var.tags
}

resource "azurerm_web_application_firewall_policy" "this" {
  name                = var.names.waf_policy
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  policy_settings {
    enabled                     = true
    mode                        = "Prevention"
    request_body_check          = true
    max_request_body_size_in_kb = 128
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = "3.2"
    }
  }
}

resource "azurerm_application_gateway" "this" {
  #checkov:skip=CKV_AZURE_217:HTTP listener until a certificate is added (runbook "Going live"); the WAF still inspects every request.
  #checkov:skip=CKV_AZURE_218:Same reason. The TLS policy AppGwSslPolicy20220101 (TLS 1.2+) applies as soon as an HTTPS listener exists.
  name                = var.names.app_gateway
  location            = var.location
  resource_group_name = var.resource_group_name
  firewall_policy_id  = azurerm_web_application_firewall_policy.this.id
  zones               = var.zones
  tags                = var.tags

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  autoscale_configuration {
    min_capacity = var.min_capacity
    max_capacity = var.max_capacity
  }

  ssl_policy {
    policy_type = "Predefined"
    policy_name = "AppGwSslPolicy20220101"
  }

  gateway_ip_configuration {
    name      = "gateway"
    subnet_id = var.subnet_id
  }

  frontend_ip_configuration {
    name                 = "public"
    public_ip_address_id = azurerm_public_ip.this.id
  }

  frontend_port {
    name = "http"
    port = 80
  }

  backend_address_pool {
    name  = local.pool
    fqdns = var.backend.fqdns
  }

  backend_http_settings {
    name                                = local.settings
    protocol                            = var.backend.protocol
    port                                = var.backend.port
    cookie_based_affinity               = "Disabled"
    request_timeout                     = 30
    pick_host_name_from_backend_address = length(var.backend.fqdns) > 0
    probe_name                          = "health"
  }

  probe {
    name                                      = "health"
    protocol                                  = var.backend.protocol
    path                                      = var.backend.health_path
    interval                                  = 30
    timeout                                   = 30
    unhealthy_threshold                       = 3
    pick_host_name_from_backend_http_settings = length(var.backend.fqdns) > 0
    host                                      = length(var.backend.fqdns) > 0 ? null : "127.0.0.1"
  }

  http_listener {
    name                           = "http"
    frontend_ip_configuration_name = "public"
    frontend_port_name             = "http"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "web"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "http"
    backend_address_pool_name  = local.pool
    backend_http_settings_name = local.settings
  }
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  name                           = "to-log-analytics"
  target_resource_id             = azurerm_application_gateway.this.id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
