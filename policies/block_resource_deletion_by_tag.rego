package torque.terraform_plan

# Blocks a Terraform plan that deletes or replaces a resource, but only for
# environments marked as protected by a tag (for example Environment = prod).
#
# The policy reads the tags from the plan itself. Torque adds its tags
# (torque-environment-id, torque-space-name, your own Torque tags, ...) to every
# taggable cloud resource, so one tagged resource in the plan is enough to mark
# the whole plan, including its untagged resources, as protected.
#
# Data:
#   protect_tag_key           tag name to look for, e.g. "Environment"
#   protect_tag_values        values that mean "protected", e.g. ["prod"]
#   allowed_delete_types      resource types that may always be deleted, e.g. ["null_resource"]
#   approved_environment_ids  environments allowed to delete on their next runs.
#                             Add an id to approve a planned replacement, remove it afterwards.
#                             Torque rejects empty lists: use ["none"] when there are none.

import input as tfplan

deny[reason] {
	not is_string(data.protect_tag_key)
	reason := "The data variable 'protect_tag_key' has to be a string."
}

deny[reason] {
	not is_array(data.protect_tag_values)
	reason := "The data variable 'protect_tag_values' has to be an array."
}

deny[reason] {
	not is_array(data.allowed_delete_types)
	reason := "The data variable 'allowed_delete_types' has to be an array."
}

deny[reason] {
	not is_array(data.approved_environment_ids)
	reason := "The data variable 'approved_environment_ids' has to be an array."
}

deny[reason] {
	plan_is_protected
	not plan_is_approved
	rc := tfplan.resource_changes[_]
	rc.change.actions[_] == "delete"
	not type_is_allowed(rc.type)
	reason := sprintf(
		"Blocked: this environment is protected (%s = %s) and the plan would %s '%s'.",
		[data.protect_tag_key, concat("/", protecting_values), describe(rc.change.actions), rc.address],
	)
}

# Every value a tag has anywhere in the plan, before or after the change.
tag_values(key) = {value |
	rc := tfplan.resource_changes[_]
	side := ["before", "after"][_]
	attribute := ["tags", "tags_all"][_]
	value := rc.change[side][attribute][key]
}

protecting_values = {value |
	value := tag_values(data.protect_tag_key)[_]
	value == data.protect_tag_values[_]
}

plan_is_protected {
	count(protecting_values) > 0
}

plan_is_approved {
	tag_values("torque-environment-id")[_] == data.approved_environment_ids[_]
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
