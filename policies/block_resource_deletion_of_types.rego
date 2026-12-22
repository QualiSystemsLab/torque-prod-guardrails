package torque.terraform_plan

import input as tfplan

# Blocks a Terraform plan that deletes or replaces a resource of a PROTECTED type.
# Every other type may be deleted or replaced freely.
#
# This is the opposite of block_resource_deletion.rego, which blocks every delete
# except the types you allow. Use this variant when only a few resource types are
# dangerous to lose (databases, clusters, buckets) and the rest are cheap to re-create.
#
# A replace is a delete plus a create, so it contains the "delete" action and is
# blocked too. Updates and creates are never blocked.
#
# Torque evaluates this policy on the plan, in the "Plan Validation" step, BEFORE apply.
# If a rule below produces a reason, the run stops there and nothing is changed.
# Scope it by assigning the policy only to the spaces that need it.
#
# Policy data:
#   protected_delete_types: resource types that must NOT be deleted or replaced.
#                           An entry can be an exact type ("aws_db_instance") or a
#                           pattern with * ("aws_rds_*", "aws_eks_*").
#                           Torque rejects empty lists: there must be at least one entry.
#
# Example data:
# {
#   "protected_delete_types": ["aws_db_instance", "aws_rds_*", "aws_eks_cluster", "aws_s3_bucket"]
# }
#
# To release a planned deletion of a protected type, remove its entry for the time of
# the change, run the update, then put it back.

deny[reason] {
    not has_protected_list
    reason := "The data variable 'protected_delete_types' has to be an array."
}

deny[reason] {
    has_protected_list
    rc := tfplan.resource_changes[_]
    rc.change.actions[_] == "delete"
    type_is_protected(rc.type)
    reason := sprintf("Blocked: the plan would %s '%s'. Resources of type '%s' are protected from deletion here.", [describe(rc.change.actions), rc.address, rc.type])
}

type_is_protected(type) {
    glob.match(data.protected_delete_types[_], ["."], type)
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

has_protected_list {
    is_array(data.protected_delete_types)
}
