# Plan-time tests for the module. The azurerm provider is mocked, so no credentials, no
# features block, and no cloud calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  name              = "nsg-ldo-uks-tst-001"
}

run "creates_nsg_with_secure_defaults" {
  command = plan

  # The eight secure default rules are applied out of the box.
  assert {
    condition     = length(azurerm_network_security_rule.this) == 8
    error_message = "The eight default rules should be created when apply_default_rules is true and no custom rules are given."
  }

  assert {
    condition     = azurerm_network_security_rule.this["DenyAllInbound"].access == "Deny" && azurerm_network_security_rule.this["DenyAllInbound"].priority == 4096
    error_message = "The default set should include an explicit inbound deny at priority 4096."
  }

  assert {
    condition     = output.resource_group_name == "rg-ldo-uks-tst-001"
    error_message = "resource_group_name should be parsed from resource_group_id."
  }
}

run "custom_rule_merges_with_defaults" {
  command = plan

  variables {
    security_rules = {
      "AllowHttpsInbound" = {
        priority                   = 200
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  assert {
    condition     = length(azurerm_network_security_rule.this) == 9
    error_message = "A custom rule should merge on top of the eight defaults (nine total)."
  }
}

run "custom_rule_overrides_default_by_name" {
  command = plan

  variables {
    security_rules = {
      # Same key as a default: overrides it rather than adding, so the count stays at eight.
      "DenyAllInbound" = {
        priority                   = 4096
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "*"
        source_port_range          = "*"
        destination_port_range     = "*"
        source_address_prefix      = "VirtualNetwork"
        destination_address_prefix = "*"
      }
    }
  }

  assert {
    condition     = length(azurerm_network_security_rule.this) == 8 && azurerm_network_security_rule.this["DenyAllInbound"].access == "Allow"
    error_message = "A custom rule with a default's name should override it, keeping the count at eight."
  }
}

run "defaults_can_be_disabled" {
  command = plan

  variables {
    apply_default_rules = false
    security_rules = {
      "AllowHttpsInbound" = {
        priority                   = 200
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  assert {
    condition     = length(azurerm_network_security_rule.this) == 1
    error_message = "With apply_default_rules = false, only the custom rules should be created."
  }
}

run "outbound_defaults_can_be_dropped" {
  command = plan

  variables {
    apply_default_outbound_rules = false
  }

  # Only the inbound default stays: the seven Allow*Outbound service-tag allows are gone.
  assert {
    condition     = length(azurerm_network_security_rule.this) == 1 && contains(keys(azurerm_network_security_rule.this), "DenyAllInbound")
    error_message = "With apply_default_outbound_rules = false, only the inbound default (DenyAllInbound) should be created."
  }

  assert {
    condition     = length([for r in values(output.security_rules) : r if r.direction == "Outbound"]) == 0
    error_message = "No outbound default should reach the effective rule set."
  }
}

run "outbound_lockdown_with_own_rules" {
  command = plan

  # The shape an outbound lockdown takes: the outbound defaults off, the caller's own allows, and a
  # deny-all outbound at 4096 beside the default DenyAllInbound at 4096 (same priority, other
  # direction, which Azure accepts).
  variables {
    apply_default_outbound_rules = false
    security_rules = {
      "AllowEntraIdOutbound" = {
        priority                   = 200
        direction                  = "Outbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "AzureActiveDirectory"
      }
      "AllowAzureCloudOutbound" = {
        priority                   = 210
        direction                  = "Outbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "AzureResourceManager"
      }
      "DenyAllOutbound" = {
        priority                   = 4096
        direction                  = "Outbound"
        access                     = "Deny"
        protocol                   = "*"
        source_port_range          = "*"
        destination_port_range     = "*"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  assert {
    condition     = length(azurerm_network_security_rule.this) == 4
    error_message = "DenyAllInbound plus the caller's three rules should be created, and no outbound default."
  }

  # A caller's rule keeps working under a default's name when the outbound defaults are off.
  assert {
    condition     = azurerm_network_security_rule.this["AllowAzureCloudOutbound"].destination_address_prefix == "AzureResourceManager" && azurerm_network_security_rule.this["AllowAzureCloudOutbound"].priority == 210
    error_message = "A custom rule named like a dropped outbound default should still be created as the caller wrote it."
  }

  assert {
    condition     = azurerm_network_security_rule.this["DenyAllOutbound"].priority == azurerm_network_security_rule.this["DenyAllInbound"].priority
    error_message = "A deny-all outbound at 4096 should sit beside the default deny-all inbound at 4096."
  }
}

run "apply_default_rules_false_wins" {
  command = plan

  variables {
    apply_default_rules          = false
    apply_default_outbound_rules = true
  }

  assert {
    condition     = length(azurerm_network_security_rule.this) == 0
    error_message = "apply_default_rules = false should drop every default, whatever apply_default_outbound_rules says."
  }
}

run "warns_on_same_direction_priority_clash" {
  command = plan

  # Same priority and direction as the default DenyAllInbound: Azure refuses it, so the check warns.
  variables {
    security_rules = {
      "AllowHttpsInbound" = {
        priority                   = 4096
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "VirtualNetwork"
        destination_address_prefix = "*"
      }
    }
  }

  expect_failures = [check.unique_rule_priorities]
}

run "associations_created_from_maps" {
  command = plan

  variables {
    subnet_associations = {
      "snet-app" = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-app"
    }
    network_interface_associations = {
      "nic-app" = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-app"
    }
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == 1 && length(azurerm_network_interface_security_group_association.this) == 1
    error_message = "Subnet and NIC associations should be created from the maps."
  }
}

run "rejects_priority_out_of_range" {
  command = plan

  variables {
    security_rules = {
      "bad" = {
        priority                   = 5000
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  expect_failures = [var.security_rules]
}

run "rejects_invalid_protocol" {
  command = plan

  variables {
    security_rules = {
      "bad" = {
        priority                   = 300
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "HTTP"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  expect_failures = [var.security_rules]
}

run "rejects_invalid_direction" {
  command = plan

  variables {
    security_rules = {
      "bad" = {
        priority                   = 300
        direction                  = "Sideways"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  expect_failures = [var.security_rules]
}

run "timeouts_reach_resources" {
  command = plan

  variables {
    timeouts = { create = "45m", delete = "40m" }
    security_rules = {
      "AllowHttpsInbound" = {
        priority                   = 200
        direction                  = "Inbound"
        access                     = "Allow"
        protocol                   = "Tcp"
        source_port_range          = "*"
        destination_port_range     = "443"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
        timeouts                   = { update = "20m" }
      }
    }
    subnet_associations = {
      "snet-app" = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-app"
    }
    subnet_association_timeouts = { create = "15m" }
    network_interface_associations = {
      "nic-app" = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-app"
    }
    network_interface_association_timeouts = { delete = "25m" }
  }

  assert {
    condition     = azurerm_network_security_group.this.timeouts.create == "45m" && azurerm_network_security_group.this.timeouts.delete == "40m"
    error_message = "The network security group's timeouts should reach the resource."
  }

  assert {
    condition     = azurerm_network_security_group.this.timeouts.read == null && azurerm_network_security_group.this.timeouts.update == null
    error_message = "Timeouts the caller leaves out should stay unset, so the provider's defaults apply."
  }

  assert {
    condition     = azurerm_network_security_rule.this["AllowHttpsInbound"].timeouts.update == "20m"
    error_message = "A rule's timeouts should reach that rule."
  }

  assert {
    condition     = azurerm_network_security_rule.this["DenyAllInbound"].timeouts.update == null
    error_message = "One rule's timeouts should not reach the other rules."
  }

  assert {
    condition     = azurerm_subnet_network_security_group_association.this["snet-app"].timeouts.create == "15m"
    error_message = "subnet_association_timeouts should reach the subnet association."
  }

  assert {
    condition     = azurerm_network_interface_security_group_association.this["nic-app"].timeouts.delete == "25m"
    error_message = "network_interface_association_timeouts should reach the network interface association."
  }
}

run "timeouts_unset_by_default" {
  command = plan

  variables {
    subnet_associations = {
      "snet-app" = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-app"
    }
    network_interface_associations = {
      "nic-app" = "/subscriptions/0000/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-app"
    }
  }

  assert {
    condition     = azurerm_network_security_group.this.timeouts.create == null && azurerm_network_security_rule.this["DenyAllInbound"].timeouts.create == null
    error_message = "No timeout should be set on the NSG or its rules unless the caller sets one."
  }

  assert {
    condition     = azurerm_subnet_network_security_group_association.this["snet-app"].timeouts.create == null && azurerm_network_interface_security_group_association.this["nic-app"].timeouts.create == null
    error_message = "No timeout should be set on the associations unless the caller sets one."
  }
}

run "default_rules_take_timeouts" {
  command = plan

  variables {
    default_rules = {
      "DenyAllInbound" = {
        priority                   = 4096
        direction                  = "Inbound"
        access                     = "Deny"
        protocol                   = "*"
        source_port_range          = "*"
        destination_port_range     = "*"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
        timeouts                   = { create = "10m" }
      }
    }
  }

  assert {
    condition     = length(azurerm_network_security_rule.this) == 1 && azurerm_network_security_rule.this["DenyAllInbound"].timeouts.create == "10m"
    error_message = "A replaced default rule set should keep each rule's timeouts."
  }
}

run "rejects_invalid_default_rule_protocol" {
  command = plan

  variables {
    default_rules = {
      "bad" = {
        priority                   = 4096
        direction                  = "Inbound"
        access                     = "Deny"
        protocol                   = "HTTP"
        source_port_range          = "*"
        destination_port_range     = "*"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  expect_failures = [var.default_rules]
}

run "rejects_invalid_default_rule_access" {
  command = plan

  variables {
    default_rules = {
      "bad" = {
        priority                   = 4096
        direction                  = "Inbound"
        access                     = "Block"
        protocol                   = "*"
        source_port_range          = "*"
        destination_port_range     = "*"
        source_address_prefix      = "*"
        destination_address_prefix = "*"
      }
    }
  }

  expect_failures = [var.default_rules]
}
