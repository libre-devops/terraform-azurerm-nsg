policytest {
  targets = ["nsg.policy.hcl"]
}

# What the module builds when only the required inputs are given: the group, with its rules beside it.
# The module leaves security_rule out, so a plan does not know it. Here it is empty.
resource "azurerm_network_security_group" "module_defaults" {
  attrs = {
    name                = "nsg-module-defaults"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "module_deny_all_inbound" {
  attrs = {
    name                        = "DenyAllInbound"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-module-defaults"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

# A deny written inside the group counts as well.
resource "azurerm_network_security_group" "inline_deny" {
  attrs = {
    name                = "nsg-inline-deny"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

# Azure's own rule lets in only the virtual network, so a deny for that is enough.
resource "azurerm_network_security_group" "inline_deny_network" {
  attrs = {
    name                = "nsg-inline-deny-network"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "VirtualNetwork"
      source_port_range          = "*"
      destination_address_prefix = "VirtualNetwork"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "own_rule_denies_network" {
  attrs = {
    name                = "nsg-own-rule-denies-network"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_denies_network" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-denies-network"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "VirtualNetwork"
    source_port_range           = "*"
    destination_address_prefix  = "VirtualNetwork"
    destination_port_range      = "*"
  }
}

# The source is a list or an application security group, so source_address_prefix is not set.
resource "azurerm_network_security_group" "inline_deny_other_form" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-deny-other-form"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = null
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "inline_outbound_deny" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-outbound-deny"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Outbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "inline_allow" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-allow"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "*"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "inline_deny_tcp_only" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-deny-tcp-only"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "Tcp"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

# Traffic from the virtual network still gets in.
resource "azurerm_network_security_group" "inline_deny_internet_only" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-deny-internet-only"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "Internet"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "inline_deny_one_source_port" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-deny-one-source-port"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "*"
      source_port_range          = "443"
      destination_address_prefix = "*"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "inline_deny_one_destination" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-deny-one-destination"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "10.0.1.4"
      destination_port_range     = "*"
    }]
  }
}

resource "azurerm_network_security_group" "inline_deny_one_port" {
  expect_failure = true
  attrs = {
    name                = "nsg-inline-deny-one-port"
    resource_group_name = "rg-example"
    security_rule = [{
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_range     = "22"
    }]
  }
}

resource "azurerm_network_security_group" "no_rules" {
  expect_failure = true
  attrs = {
    name                = "nsg-no-rules"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_group" "rules_unset" {
  expect_failure = true
  attrs = {
    name                = "nsg-rules-unset"
    resource_group_name = "rg-example"
    security_rule       = null
  }
}

# A group of the same name somewhere else has the deny, not this one.
resource "azurerm_network_security_group" "deny_in_another_resource_group" {
  expect_failure = true
  attrs = {
    name                = "nsg-deny-in-another-resource-group"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "deny_in_another_resource_group" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-other"
    network_security_group_name = "nsg-deny-in-another-resource-group"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_outbound" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-outbound"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_outbound" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-outbound"
    priority                    = 4096
    direction                   = "Outbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_allows" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-allows"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_allows" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-allows"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Allow"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_tcp_only" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-tcp-only"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_tcp_only" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-tcp-only"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "Tcp"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_internet_only" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-internet-only"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_internet_only" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-internet-only"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "Internet"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_one_source_port" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-one-source-port"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_one_source_port" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-one-source-port"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "443"
    destination_address_prefix  = "*"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_one_destination" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-one-destination"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_one_destination" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-one-destination"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "10.0.1.4"
    destination_port_range      = "*"
  }
}

resource "azurerm_network_security_group" "own_rule_one_port" {
  expect_failure = true
  attrs = {
    name                = "nsg-own-rule-one-port"
    resource_group_name = "rg-example"
    security_rule       = []
  }
}

resource "azurerm_network_security_rule" "own_rule_one_port" {
  attrs = {
    name                        = "ExampleRule"
    resource_group_name         = "rg-example"
    network_security_group_name = "nsg-own-rule-one-port"
    priority                    = 4096
    direction                   = "Inbound"
    access                      = "Deny"
    protocol                    = "*"
    source_address_prefix       = "*"
    source_port_range           = "*"
    destination_address_prefix  = "*"
    destination_port_range      = "22"
  }
}
