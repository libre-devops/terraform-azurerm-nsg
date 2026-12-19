# A network security group plus its rules and, optionally, its subnet and network interface
# associations. Rules are standalone azurerm_network_security_rule resources (NOT inline security_rule
# blocks) keyed by rule name: standalone rules are non-authoritative, so a rule added out of band (for
# example a temporary "allow my IP" rule from an operational dance) coexists rather than being wiped on
# the next apply. Secure default rules (an explicit inbound deny plus curated outbound service-tag
# allows) are merged in by default and can be overridden per name or turned off entirely. Subnets and
# NICs are owned elsewhere; this module associates them by id, keyed by name (static keys) so the ids
# may be computed in the same apply. The resource group is passed by id and parsed.
locals {
  rg                  = provider::azurerm::parse_resource_id(var.resource_group_id)
  resource_group_name = local.rg.resource_group_name

  # The defaults in play: none when apply_default_rules is false, and only the inbound ones when
  # apply_default_outbound_rules is false (an outbound lockdown brings its own allows and deny).
  default_rules = {
    for k, r in var.default_rules : k => r
    if var.apply_default_rules && (var.apply_default_outbound_rules || r.direction != "Outbound")
  }

  # Custom rules win over defaults of the same name.
  security_rules = merge(local.default_rules, var.security_rules)
}

# The inline security_rule argument is not set: rules are the azurerm_network_security_rule resources
# below, and setting both would make the two fight over the same rules (and make the rule set
# authoritative, wiping rules added out of band).
resource "azurerm_network_security_group" "this" {
  resource_group_name = local.resource_group_name
  location            = var.location
  tags                = var.tags

  name = var.name

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

resource "azurerm_network_security_rule" "this" {
  for_each = local.security_rules

  resource_group_name         = local.resource_group_name
  network_security_group_name = azurerm_network_security_group.this.name

  name                                       = each.key
  priority                                   = each.value.priority
  direction                                  = each.value.direction
  access                                     = each.value.access
  protocol                                   = each.value.protocol
  description                                = each.value.description
  source_port_range                          = each.value.source_port_range
  source_port_ranges                         = each.value.source_port_ranges
  destination_port_range                     = each.value.destination_port_range
  destination_port_ranges                    = each.value.destination_port_ranges
  source_address_prefix                      = each.value.source_address_prefix
  source_address_prefixes                    = each.value.source_address_prefixes
  destination_address_prefix                 = each.value.destination_address_prefix
  destination_address_prefixes               = each.value.destination_address_prefixes
  source_application_security_group_ids      = each.value.source_application_security_group_ids
  destination_application_security_group_ids = each.value.destination_application_security_group_ids

  timeouts {
    create = each.value.timeouts.create
    read   = each.value.timeouts.read
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

# The associations' items are plain ids, so their timeouts come from one input per kind
# (subnet_association_timeouts / network_interface_association_timeouts) and apply to every
# association of that kind.
resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = var.subnet_associations

  subnet_id                 = each.value
  network_security_group_id = azurerm_network_security_group.this.id

  timeouts {
    create = var.subnet_association_timeouts.create
    read   = var.subnet_association_timeouts.read
    delete = var.subnet_association_timeouts.delete
  }
}

resource "azurerm_network_interface_security_group_association" "this" {
  for_each = var.network_interface_associations

  network_interface_id      = each.value
  network_security_group_id = azurerm_network_security_group.this.id

  timeouts {
    create = var.network_interface_association_timeouts.create
    read   = var.network_interface_association_timeouts.read
    delete = var.network_interface_association_timeouts.delete
  }
}
