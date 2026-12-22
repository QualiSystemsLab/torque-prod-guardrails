# Test module for policies/block_resource_deletion_of_types.rego. No cloud provider needed.
# terraform_data stands in for the protected type (e.g. aws_security_group): changing
# var.description forces a REPLACE, just like changing an SG's description does in AWS.
# null_resource stands in for an unprotected type: changing var.rule_version replaces it.
terraform {
  required_providers {
    null = { source = "hashicorp/null" }
  }
}

variable "description" { type = string }
variable "rule_version" { type = string }

resource "terraform_data" "protected" {
  input            = var.description
  triggers_replace = [var.description]
}

resource "null_resource" "unprotected" {
  triggers = { version = var.rule_version }
}

output "protected_id" { value = terraform_data.protected.id }
