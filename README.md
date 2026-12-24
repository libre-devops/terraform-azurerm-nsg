<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Network Security Group

Creates an Azure network security group with secure default rules, your own rules, and optional subnet and NIC associations.

[![CI](https://github.com/libre-devops/terraform-azurerm-nsg/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-nsg/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-nsg?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-nsg/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-nsg)](./LICENSE)

---

## Overview

A network security group with a secure baseline out of the box: an explicit catch-all inbound deny
plus curated outbound allows to essential Azure service tags (`apply_default_rules`, on by default;
`apply_default_outbound_rules = false` keeps the inbound deny and drops the outbound allows).
Add your own rules in `security_rules`, keyed by name; a custom rule with a default's name overrides
it. Rules are **standalone** `azurerm_network_security_rule` resources rather than inline
`security_rule` blocks, so they are non-authoritative: a rule added out of band (for example a
temporary "allow my IP" rule) is left in place rather than wiped on the next apply. Optionally attach
the NSG to subnets and/or NICs: those are owned elsewhere, and this module **associates them by id**,
keyed by name so the ids can be **computed in the same apply** without breaking `for_each`. Composes
naturally with the `network`/`subnet` modules.

Every argument and block of the four resources can be set through an input, except the network
security group's inline `security_rule`, left out on purpose: rules are `azurerm_network_security_rule`
resources, and both would manage the same rules (and the inline form would wipe rules added out of
band).

**Timeouts:** `timeouts` sets the network security group's, each rule in `security_rules` (and
`default_rules`) takes its own `timeouts`, and `subnet_association_timeouts` /
`network_interface_association_timeouts` set those of every subnet / NIC association the module
creates (their map values are plain ids, so there is one setting per kind). Every key is optional with
no default, so the provider's own default applies unless you set one.

## Usage

```hcl
module "nsg" {
  source  = "libre-devops/nsg/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  name = "nsg-ldo-uks-prd-001"

  # Merged on top of the secure defaults (an inbound deny + Azure service-tag outbound allows).
  security_rules = {
    "AllowHttpsInbound" = {
      priority                   = 200
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "443"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "*"
    }
  }

  subnet_associations = { "snet-app-vnet-ldo-uks-prd-001" = module.network.subnet_ids["snet-app-vnet-ldo-uks-prd-001"] }
}
```

## Locking down outbound

The default outbound allows (`AllowAzureActiveDirectoryOutbound`, `AllowAzureBackupOutbound`,
`AllowAzureCloudOutbound`, `AllowAzureKeyVaultOutbound`, `AllowAzureLoadBalancerOutbound`,
`AllowAzureMonitorOutbound` and `AllowStorageOutbound`, priorities 4020 to 4050, any port) change
nothing on their own: Azure's default `AllowInternetOutBound` at 65001 already allows all outbound
traffic. They only take effect under an outbound deny, and then `AzureCloud` admits every Azure
public address, other customers' included, and `Storage` every storage account. Microsoft's service
tags page says the same of `AzureCloud`: "In most scenarios, we don't recommend allowing traffic from
all Azure IPs since IPs used by other Azure customers are included as part of the service tag."

To restrict outbound, set `apply_default_outbound_rules = false`, then list what the workload needs
and a deny in `security_rules`. `DenyAllInbound` stays. A deny-all outbound can share priority 4096
with it, because Azure only refuses two rules with the same priority and the same direction:

```hcl
module "nsg" {
  source  = "libre-devops/nsg/azurerm"
  version = "~> 5.2"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  name = "nsg-ldo-uks-prd-001"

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
```

A deny-all outbound also blocks the `VirtualNetwork` traffic Azure's `AllowVnetOutBound` (65000)
would allow, so allow the subnets the workload talks to above it. DNS to Azure's resolver
(168.63.129.16) is not subject to NSG rules unless a rule names the `AzurePlatformDNS` tag.

## Upgrading to 5.2

Nothing changes by default. `apply_default_outbound_rules` is new and defaults to `true`, the
behaviour before it existed. The `unique_rule_priorities` check now compares priorities per
direction, as Azure does, so an inbound and an outbound rule at the same priority no longer warn.

## Upgrading from 4.x

This release needs azurerm `>= 5.0.0, < 6.0.0`. None of the four resources had an argument removed or
renamed in azurerm 5, so no input changes: a 4.x call works unchanged.

azurerm 5 registers no resource providers by default, so the calling stack's provider block should
list what it needs, for example `resource_providers_to_register = ["Microsoft.Network"]` (or the
subscription must already have it registered).

Everything else is new and optional: `timeouts`, `subnet_association_timeouts`,
`network_interface_association_timeouts`, and `timeouts` on each rule in `security_rules` and
`default_rules`. The `security_rules` output gains that `timeouts` key on every rule. A replacement
`default_rules` map is now checked for direction, access and protocol, as `security_rules` already
was; those are the values azurerm accepts, so a map that planned before still does.

## Examples

- [`examples/minimal`](./examples/minimal) - an NSG with the secure defaults, associated with one
  subnet.
- [`examples/complete`](./examples/complete) - an NSG with several custom rules (including one that
  overrides a default and one using an application security group), associated with multiple subnets
  from a `subnet-calculator`-driven network and a NIC, with timeouts.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `inbound_denied_by_default` | `azurerm_network_security_group` | Add an inbound rule that denies everything at a priority such as 4096, and allow what you need above it, load balancer probes included, so that Azure's own AllowVNetInBound rule does not let in the whole virtual network. Ignore this if the rules are kept in another workspace, or if traffic inside the network is meant to be open. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror the action,
including the storage firewall dance; `just e2e` applies an example then always destroys it,
defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_network_interface_security_group_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_interface_security_group_association) | resource |
| [azurerm_network_security_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_security_group) | resource |
| [azurerm_network_security_rule.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_security_rule) | resource |
| [azurerm_subnet_network_security_group_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_network_security_group_association) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_apply_default_outbound_rules"></a> [apply\_default\_outbound\_rules](#input\_apply\_default\_outbound\_rules) | Whether the outbound rules in default\_rules (the Allow*Outbound service-tag allows) are merged in. Inbound defaults such as DenyAllInbound are unaffected. The outbound allows change nothing on their own, because Azure's AllowInternetOutBound (65001) already allows all outbound traffic; they only matter under an outbound deny, and AzureCloud covers every Azure public address, other customers' included. Set to false when you lock outbound down with your own allows and deny in security\_rules. Has no effect when apply\_default\_rules is false. | `bool` | `true` | no |
| <a name="input_apply_default_rules"></a> [apply\_default\_rules](#input\_apply\_default\_rules) | Whether to merge the module's secure default rules (default\_rules) in with your security\_rules. Custom rules of the same name override a default. Set to false to manage the rule set entirely yourself. | `bool` | `true` | no |
| <a name="input_default_rules"></a> [default\_rules](#input\_default\_rules) | The module's secure default rules, merged in when apply\_default\_rules is true: an explicit inbound deny (priority 4096) plus curated outbound allows to essential Azure service tags. Override an individual default by giving a security\_rules entry the same key, or replace this whole map to change the baseline. Each rule may set timeouts (create, read, update, delete, for example "30m"); a key left unset uses the provider's default. | <pre>map(object({<br/>    priority                                   = number<br/>    direction                                  = string<br/>    access                                     = string<br/>    protocol                                   = string<br/>    description                                = optional(string)<br/>    source_port_range                          = optional(string)<br/>    source_port_ranges                         = optional(list(string))<br/>    destination_port_range                     = optional(string)<br/>    destination_port_ranges                    = optional(list(string))<br/>    source_address_prefix                      = optional(string)<br/>    source_address_prefixes                    = optional(list(string))<br/>    destination_address_prefix                 = optional(string)<br/>    destination_address_prefixes               = optional(list(string))<br/>    source_application_security_group_ids      = optional(list(string))<br/>    destination_application_security_group_ids = optional(list(string))<br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      read   = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }), {})<br/>  }))</pre> | <pre>{<br/>  "AllowAzureActiveDirectoryOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "AzureActiveDirectory",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4050,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "AllowAzureBackupOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "AzureBackup",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4045,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "AllowAzureCloudOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "AzureCloud",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4040,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "AllowAzureKeyVaultOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "AzureKeyVault",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4035,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "AllowAzureLoadBalancerOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "AzureLoadBalancer",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4030,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "AllowAzureMonitorOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "AzureMonitor",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4025,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "AllowStorageOutbound": {<br/>    "access": "Allow",<br/>    "destination_address_prefix": "Storage",<br/>    "destination_port_range": "*",<br/>    "direction": "Outbound",<br/>    "priority": 4020,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  },<br/>  "DenyAllInbound": {<br/>    "access": "Deny",<br/>    "description": "Explicit catch-all inbound deny; allow only what you need above it.",<br/>    "destination_address_prefix": "*",<br/>    "destination_port_range": "*",<br/>    "direction": "Inbound",<br/>    "priority": 4096,<br/>    "protocol": "*",<br/>    "source_address_prefix": "*",<br/>    "source_port_range": "*"<br/>  }<br/>}</pre> | no |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the network security group. | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Name of the network security group. | `string` | n/a | yes |
| <a name="input_network_interface_association_timeouts"></a> [network\_interface\_association\_timeouts](#input\_network\_interface\_association\_timeouts) | Timeouts for every network interface association this module creates (create, read and delete, for example "30m"). Each key left unset uses the provider's default. | <pre>object({<br/>    create = optional(string)<br/>    read   = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_network_interface_associations"></a> [network\_interface\_associations](#input\_network\_interface\_associations) | Network interfaces to associate this NSG with, keyed by a logical name with the NIC id as the value (ids may be computed in the same apply; the static keys keep for\_each valid). Prefer subnet associations where you can. | `map(string)` | `{}` | no |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the NSG in. The name and subscription are parsed from it (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_security_rules"></a> [security\_rules](#input\_security\_rules) | Your NSG rules, keyed by rule name. Merged over default\_rules (a rule here with the same name as a default overrides it). Each rule needs priority (100 to 4096, unique within the NSG), direction (Inbound/Outbound), access (Allow/Deny), and protocol (Tcp/Udp/Icmp/Esp/Ah/*); set exactly one of the singular or plural form for each of source\_port, destination\_port, source\_address, and destination\_address. timeouts (create, read, update, delete, for example "30m") sets the rule's own timeouts; a key left unset uses the provider's default. | <pre>map(object({<br/>    priority                                   = number<br/>    direction                                  = string<br/>    access                                     = string<br/>    protocol                                   = string<br/>    description                                = optional(string)<br/>    source_port_range                          = optional(string)<br/>    source_port_ranges                         = optional(list(string))<br/>    destination_port_range                     = optional(string)<br/>    destination_port_ranges                    = optional(list(string))<br/>    source_address_prefix                      = optional(string)<br/>    source_address_prefixes                    = optional(list(string))<br/>    destination_address_prefix                 = optional(string)<br/>    destination_address_prefixes               = optional(list(string))<br/>    source_application_security_group_ids      = optional(list(string))<br/>    destination_application_security_group_ids = optional(list(string))<br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      read   = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_subnet_association_timeouts"></a> [subnet\_association\_timeouts](#input\_subnet\_association\_timeouts) | Timeouts for every subnet association this module creates (create, read and delete, for example "30m"). Each key left unset uses the provider's default. | <pre>object({<br/>    create = optional(string)<br/>    read   = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_subnet_associations"></a> [subnet\_associations](#input\_subnet\_associations) | Subnets to associate this NSG with, keyed by subnet name with the subnet id as the value (ids may be computed in the same apply; the static keys keep for\_each valid). Leave empty to associate the NSG elsewhere, for example from the network or subnet module. | `map(string)` | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the network security group. | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for the network security group's create, read, update and delete operations (for example "30m"). Each key left unset uses the provider's default. | <pre>object({<br/>    create = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_id"></a> [id](#output\_id) | The id of the network security group. |
| <a name="output_name"></a> [name](#output\_name) | The name of the network security group. |
| <a name="output_network_interface_association_ids"></a> [network\_interface\_association\_ids](#output\_network\_interface\_association\_ids) | Map of logical name to network interface NSG association id (only the associations this module creates). |
| <a name="output_network_security_group"></a> [network\_security\_group](#output\_network\_security\_group) | The full azurerm\_network\_security\_group resource. |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Resource group name parsed from resource\_group\_id. |
| <a name="output_security_rule_ids"></a> [security\_rule\_ids](#output\_security\_rule\_ids) | Map of rule name to network security rule id (the effective merged rule set). |
| <a name="output_security_rules"></a> [security\_rules](#output\_security\_rules) | The effective merged rule set (defaults plus custom), keyed by rule name. |
| <a name="output_subnet_association_ids"></a> [subnet\_association\_ids](#output\_subnet\_association\_ids) | Map of subnet name to subnet NSG association id (only the associations this module creates). |
| <a name="output_subscription_id"></a> [subscription\_id](#output\_subscription\_id) | Subscription id parsed from resource\_group\_id. |
| <a name="output_tags"></a> [tags](#output\_tags) | The tags applied to the network security group. |
<!-- END_TF_DOCS -->
