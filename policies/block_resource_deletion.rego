package torque.terraform_plan

import input as tfplan

# Blocks a Terraform plan that deletes or replaces a resource.
# (A replace is a delete plus a create, so it contains the "delete" action.)
#
# Torque evaluates this policy on the plan, in the "Plan Validation" step, BEFORE apply.
# If a rule below produces a reason, the run stops there and nothing is changed.
#
# Scope it to production by assigning the policy only to the production spaces.
#
# Policy data:
#   allowed_delete_types: resource types that MAY be deleted or replaced.
#                         Keep helper resources here (null_resource is replaced on
#                         every run by many modules). The list must not be empty.
#
# Example data:
# {
#   "allowed_delete_types": ["null_resource"]
# }

deny[reason] {
    not is_array(data.allowed_delete_types)
    reason := "The data variable 'allowed_delete_types' has to be an array."
}

deny[reason] {
    is_array(data.allowed_delete_types)
    rc := tfplan.resource_changes[_]
    rc.change.actions[_] == "delete"
    not type_is_allowed(rc.type)
    reason := sprintf("Blocked: the plan would %s '%s'. Deleting or replacing resources of type '%s' is not allowed here.", [describe(rc.change.actions), rc.address, rc.type])
}

type_is_allowed(type) {
    data.allowed_delete_types[_] == type
}

describe(actions) = "REPLACE (delete and re-create)" {
    actions[_] == "create"
}

describe(actions) = "DELETE" {
    not contains_create(actions)
}

contains_create(actions) {
    actions[_] == "create"
}
