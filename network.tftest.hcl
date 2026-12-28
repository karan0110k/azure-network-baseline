# All runs use a fake provider and plan only. No Azure credentials required.
mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    override_during = plan
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-atlas-dev"
    }
  }
}

variables {
  environment  = "dev"
  network_cidr = "10.42.0.0/16"
}

run "dev_network" {
  command = plan
  assert {
    condition     = output.resource_group_name == "rg-atlas-dev" && length(azurerm_role_assignment.reader) == 0
    error_message = "The baseline must have an environment-specific name and no implicit role grants."
  }
  assert {
    condition = output.subnet_cidrs == {
      management  = "10.42.1.0/24"
      application = "10.42.2.0/24"
      data        = "10.42.3.0/24"
    }
    error_message = "Unexpected address allocation."
  }
  assert {
    condition = length(azurerm_subnet_network_security_group_association.tier) == 3 && alltrue([
      for tier, subnet in azurerm_subnet.tier :
      subnet.address_prefixes[0] == output.subnet_cidrs[tier] && !subnet.default_outbound_access_enabled
    ])
    error_message = "Each subnet needs its expected prefix, an NSG and default outbound access disabled."
  }
  assert {
    condition = alltrue([for tier, nsg in azurerm_network_security_group.tier :
      length(nsg.security_rule) == (tier == "data" ? 2 : 1) &&
      anytrue([for rule in nsg.security_rule :
        rule.access == "Deny" && rule.direction == "Inbound" && rule.priority == 4000 &&
        rule.source_address_prefix == "*" && rule.destination_address_prefix == "*" &&
        rule.protocol == "*" && rule.source_port_range == "*" && rule.destination_port_range == "*"
      ])
    ])
    error_message = "All tiers must deny other ingress. Only the data tier gets an exception."
  }
  assert {
    condition = anytrue([for rule in azurerm_network_security_group.tier["data"].security_rule :
      rule.access == "Allow" && rule.direction == "Inbound" && rule.priority == 100 &&
      rule.protocol == "Tcp" && rule.destination_port_range == "5432" &&
      rule.source_address_prefix == output.subnet_cidrs.application &&
      rule.destination_address_prefix == output.subnet_cidrs.data
    ])
    error_message = "The exception must allow only application-to-data PostgreSQL traffic."
  }
}

run "prod_addressing" {
  command = plan
  variables {
    environment  = "prod"
    network_cidr = "10.52.0.0/16"
  }
  assert {
    condition     = output.subnet_cidrs.data == "10.52.3.0/24" && azurerm_virtual_network.zone.tags["environment"] == "prod" && output.resource_group_name == "rg-atlas-prod"
    error_message = "Environment inputs must propagate to addresses, names and tags."
  }
}

run "optional_reader" {
  command = plan
  variables {
    reader_group_id = "11111111-1111-1111-1111-111111111111"
  }
  assert {
    condition = (
      length(azurerm_role_assignment.reader) == 1 &&
      azurerm_role_assignment.reader[0].role_definition_name == "Reader" &&
      azurerm_role_assignment.reader[0].principal_type == "Group" &&
      azurerm_role_assignment.reader[0].principal_id == var.reader_group_id &&
      azurerm_role_assignment.reader[0].scope == azurerm_resource_group.zone.id
    )
    error_message = "Only the supplied group should receive Reader at resource-group scope."
  }
}

run "reject_public_network" {
  command = plan
  variables { network_cidr = "203.0.0.0/16" }
  expect_failures = [var.network_cidr]
}

run "reject_host_bits" {
  command = plan
  variables { network_cidr = "10.42.1.0/16" }
  expect_failures = [var.network_cidr]
}

run "reject_unknown_environment" {
  command = plan
  variables { environment = "production" }
  expect_failures = [var.environment]
}

run "reject_invalid_group" {
  command = plan
  variables { reader_group_id = "not-an-object-id" }
  expect_failures = [var.reader_group_id]
}
