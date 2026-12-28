locals {
  name = "${var.project}-${var.environment}"
  tags = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }

  # Fixed indices keep existing addresses stable when adding another tier.
  subnet_cidrs = {
    for tier, index in { management = 1, application = 2, data = 3 } :
    tier => cidrsubnet(var.network_cidr, 8, index)
  }
}

resource "azurerm_resource_group" "zone" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "zone" {
  name                = "vnet-${local.name}"
  location            = azurerm_resource_group.zone.location
  resource_group_name = azurerm_resource_group.zone.name
  address_space       = [var.network_cidr]
  tags                = local.tags
}

resource "azurerm_subnet" "tier" {
  for_each                        = local.subnet_cidrs
  name                            = "snet-${each.key}"
  resource_group_name             = azurerm_resource_group.zone.name
  virtual_network_name            = azurerm_virtual_network.zone.name
  address_prefixes                = [each.value]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "tier" {
  for_each            = local.subnet_cidrs
  name                = "nsg-${local.name}-${each.key}"
  location            = azurerm_resource_group.zone.location
  resource_group_name = azurerm_resource_group.zone.name
  tags                = local.tags

  # Override Azure's default inbound VNet allow. Add exceptions before priority 4000.
  security_rule {
    name                       = "deny-other-inbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  dynamic "security_rule" {
    for_each = each.key == "data" ? [local.subnet_cidrs.application] : []
    content {
      name                       = "allow-application-postgres"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "5432"
      source_address_prefix      = security_rule.value
      destination_address_prefix = each.value
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "tier" {
  for_each                  = local.subnet_cidrs
  subnet_id                 = azurerm_subnet.tier[each.key].id
  network_security_group_id = azurerm_network_security_group.tier[each.key].id
}

resource "azurerm_role_assignment" "reader" {
  count                = var.reader_group_id == null ? 0 : 1
  scope                = azurerm_resource_group.zone.id
  role_definition_name = "Reader"
  principal_type       = "Group"
  principal_id         = var.reader_group_id
}

output "subnet_cidrs" {
  description = "IPv4 allocation by workload tier."
  value       = local.subnet_cidrs
}

output "subnet_ids" {
  description = "Subnets ready for a consuming module once NSG associations are complete."
  value       = { for tier, subnet in azurerm_subnet.tier : tier => subnet.id }
  depends_on  = [azurerm_subnet_network_security_group_association.tier]
}

output "resource_group_name" {
  value = azurerm_resource_group.zone.name
}
