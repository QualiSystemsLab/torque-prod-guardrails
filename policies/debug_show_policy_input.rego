package torque.terraform_plan

# Diagnostic policy. It always denies, and the deny message is the input the
# policy received. Use it to see exactly what a Terraform plan policy can read.
#
# Assign it to a test space only, run one launch or update there, read the
# Plan Validation message, then disable the policy. Nothing is applied while it
# is enabled, because every plan is denied.

deny[reason] {
	keys := [k | some k; _ = input[k]]
	reason := sprintf("POLICY INPUT KEYS: %v", [keys])
}

deny[reason] {
	reason := sprintf("POLICY INPUT: %s", [json.marshal(input)])
}
