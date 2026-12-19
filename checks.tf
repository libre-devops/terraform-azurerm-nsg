# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# Azure refuses two rules with the same priority and direction (Learn, "Network security groups":
# "You can't create two security rules with the same priority and direction"), so an inbound and an
# outbound rule may share one, for example a DenyAllOutbound at 4096 beside the default
# DenyAllInbound. A collision between a custom rule and a default is the usual cause; override the
# default by name, or pick a different priority.
check "unique_rule_priorities" {
  assert {
    condition     = length(local.security_rules) == length(distinct([for r in values(local.security_rules) : "${r.direction}/${r.priority}"]))
    error_message = "Two or more NSG rules in the same direction share a priority. Azure needs priorities unique per direction (custom rules merge over defaults by name, so a clash usually means a duplicated priority rather than an overridden default)."
  }
}
