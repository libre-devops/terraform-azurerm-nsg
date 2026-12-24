# The secure default of this module's network security groups. In an HCP Terraform or Terraform Enterprise
# policy set it checks every azurerm_network_security_group in a plan, whichever module or resource block it
# comes from. The deny can be an azurerm_network_security_rule in the same plan, or in security_rule.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_network_security_group" "inbound_denied_by_default" {
  enforcement_level = "advisory"

  locals {
    # Azure's own rule lets in the VirtualNetwork tag, so a deny for that tag is as good as one for *.
    network = ["*", "VirtualNetwork"]

    # Rules can be resources of their own as well. A plan that has only those does not know
    # security_rule yet.
    own_denies = core::getresources("azurerm_network_security_rule", {
      resource_group_name         = attrs.resource_group_name
      network_security_group_name = attrs.name
      direction                   = "Inbound"
      access                      = "Deny"
      protocol                    = "*"
      source_port_range           = "*"
      destination_port_range      = "*"
    })
    denied_by_own_rule = core::anytrue([
      for rule in local.own_denies : core::alltrue([
        core::anytrue([for prefix in local.network : rule.source_address_prefix == prefix]),
        core::anytrue([for prefix in local.network : rule.destination_address_prefix == prefix]),
      ])
    ])
    denied_inline = attrs.security_rule != null ? core::anytrue([
      for rule in attrs.security_rule : core::alltrue([
        rule.direction == "Inbound",
        rule.access == "Deny",
        rule.protocol == "*",
        rule.source_port_range == "*",
        rule.destination_port_range == "*",
        core::anytrue([for prefix in local.network : rule.source_address_prefix == prefix]),
        core::anytrue([for prefix in local.network : rule.destination_address_prefix == prefix]),
      ])
    ]) : false
  }

  enforce {
    condition     = core::anytrue([local.denied_by_own_rule, local.denied_inline])
    error_message = "Add an inbound rule that denies everything at a priority such as 4096, and allow what you need above it, load balancer probes included, so that Azure's own AllowVNetInBound rule does not let in the whole virtual network. Ignore this if the rules are kept in another workspace, or if traffic inside the network is meant to be open."
  }
}
