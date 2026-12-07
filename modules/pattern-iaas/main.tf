# IaaS pattern: a web tier and an app tier, each a Linux VM scale set.
#
#   users -> [Application Gateway WAF | internal load balancer] -> web VMSS :80
#         -> internal load balancer -> app VMSS :8080 -> database private endpoint
#
# The tiers are one nested map, so both get the same hardening:
# no public IPs, SSH keys only, Entra ID sign-in, Trusted Launch, managed identity.
# The VMs serve a placeholder page with Python's built-in web server so the
# health probes pass without any internet access; replace it with the real app.

locals {
  vm_size = {
    small  = "Standard_B2s_v2"
    medium = "Standard_D2s_v5"
    large  = "Standard_D4s_v5"
  }

  tiers = {
    web = { subnet = "web", port = 80, use_lb = !var.public_ingress }
    app = { subnet = "app", port = 8080, use_lb = true }
  }
  lb_tiers = { for k, v in local.tiers : k => v if v.use_lb }

  cloud_init = { for k, v in local.tiers : k => <<-EOT
    #cloud-config
    write_files:
      - path: /srv/www/index.html
        content: "${k} tier of ${var.app_name} is running\n"
      - path: /etc/systemd/system/placeholder.service
        content: |
          [Unit]
          Description=Placeholder ${k} page
          After=network.target
          [Service]
          ExecStart=/usr/bin/python3 -m http.server ${v.port} --directory /srv/www
          Restart=always
          [Install]
          WantedBy=multi-user.target
    runcmd:
      - systemctl daemon-reload
      - systemctl enable --now placeholder.service
    EOT
  }
}

resource "azurerm_user_assigned_identity" "this" {
  name                = "${var.names.identity_prefix}-vmss"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# ---------- Internal load balancers (one per tier that needs one) ----------

resource "azurerm_lb" "this" {
  for_each = local.lb_tiers

  name                = "${var.names.load_balancer}-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Standard"
  tags                = var.tags

  frontend_ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_ids[each.value.subnet]
    private_ip_address_allocation = "Dynamic"
    zones                         = length(var.zones) > 0 ? var.zones : null
  }
}

resource "azurerm_lb_backend_address_pool" "this" {
  for_each = local.lb_tiers

  name            = "${each.key}-pool"
  loadbalancer_id = azurerm_lb.this[each.key].id
}

resource "azurerm_lb_probe" "this" {
  for_each = local.lb_tiers

  name            = "${each.key}-http"
  loadbalancer_id = azurerm_lb.this[each.key].id
  protocol        = "Http"
  port            = each.value.port
  request_path    = "/"
}

resource "azurerm_lb_rule" "this" {
  for_each = local.lb_tiers

  name                           = "${each.key}-http"
  loadbalancer_id                = azurerm_lb.this[each.key].id
  protocol                       = "Tcp"
  frontend_port                  = each.value.port
  backend_port                   = each.value.port
  frontend_ip_configuration_name = "internal"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.this[each.key].id]
  probe_id                       = azurerm_lb_probe.this[each.key].id
  disable_outbound_snat          = true
}

# ---------- VM scale sets ----------

resource "azurerm_linux_virtual_machine_scale_set" "this" {
  for_each = local.tiers

  name                            = "${var.names.vmss_prefix}-${each.key}"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  sku                             = local.vm_size[var.size]
  instances                       = var.instance_count
  zones                           = length(var.zones) > 0 ? var.zones : null
  zone_balance                    = length(var.zones) > 0
  admin_username                  = "azureadmin"
  disable_password_authentication = true
  secure_boot_enabled             = true
  vtpm_enabled                    = true
  # Disks and temp files encrypted on the host. Needs the one-time
  # EncryptionAtHost feature registration (runbook Part A).
  encryption_at_host_enabled = true
  upgrade_mode               = "Manual"
  custom_data                = base64encode(local.cloud_init[each.key])
  tags                       = merge(var.tags, { tier = each.key })

  admin_ssh_key {
    username   = "azureadmin"
    public_key = var.ssh_public_key
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.this.id]
  }

  # Managed boot diagnostics storage (no storage account to secure).
  boot_diagnostics {}

  network_interface {
    name    = "nic"
    primary = true

    ip_configuration {
      name                                         = "internal"
      primary                                      = true
      subnet_id                                    = var.subnet_ids[each.value.subnet]
      load_balancer_backend_address_pool_ids       = each.value.use_lb ? [azurerm_lb_backend_address_pool.this[each.key].id] : null
      application_gateway_backend_address_pool_ids = each.value.use_lb ? null : [var.app_gateway_backend_pool_id]
    }
  }

  # Sign in with Entra ID accounts instead of shared SSH keys.
  extension {
    name                       = "AADSSHLoginForLinux"
    publisher                  = "Microsoft.Azure.ActiveDirectory"
    type                       = "AADSSHLoginForLinux"
    type_handler_version       = "1.0"
    auto_upgrade_minor_version = true
  }
}
