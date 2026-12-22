# Test module for policies/block_resource_deletion_of_types.rego. No cloud account needed.
# null_resource stands in for the protected type (e.g. aws_security_group): changing
# var.description forces a REPLACE, just like changing an SG's description does in AWS.
# random_id stands in for an unprotected type: changing var.rule_version replaces it.
terraform {
  required_providers {
    null   = { source = "hashicorp/null" }
    random = { source = "hashicorp/random" }
  }
}

variable "description" { type = string }
variable "rule_version" { type = string }

resource "null_resource" "protected" {
  triggers = { description = var.description }
}

resource "random_id" "unprotected" {
  byte_length = 4
  keepers     = { version = var.rule_version }
}

output "protected_id" { value = null_resource.protected.id }
