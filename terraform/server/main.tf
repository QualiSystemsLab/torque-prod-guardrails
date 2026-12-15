# Demo module. It needs no cloud account: terraform_data is built into Terraform (>= 1.4).
#
# "pending_replacement" reproduces a common production trap: the code and the real
# resource never match, so EVERY plan says the resource "must be replaced", even when
# the update was only meant to change something small (a tag, for example).
# A real-world cause is an aws_instance whose AMI brings an extra EBS volume that the
# code does not declare: every plan then shows "ebs_block_device # forces replacement".

terraform {
  required_version = ">= 1.4"
}

variable "release" {
  type        = string
  description = "Changing this value forces a replacement of the server."
  default     = "v1"
}

variable "pending_replacement" {
  type        = bool
  description = "true = every plan wants to replace the server (permanent code/resource mismatch)."
  default     = true
}

resource "terraform_data" "server" {
  input = {
    name    = "demo-server"
    release = var.release
  }

  # timestamp() changes on every plan, so the resource is always planned for replacement.
  triggers_replace = var.pending_replacement ? timestamp() : var.release
}

output "server_id" {
  value = terraform_data.server.id
}
