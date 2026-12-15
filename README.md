# Torque production guardrails (demo)

A small, cloud-free demo of three ways to stop a Torque environment update from
deleting or replacing production resources by surprise.

| Guardrail | Where | What it does |
|---|---|---|
| Block | `policies/block_resource_deletion.rego` | A Torque policy that fails the run at **Plan Validation** when the Terraform plan deletes or replaces a resource. |
| Approve | `blueprints/guarded-server-approval.yaml` | `auto-approve: false` on the Terraform grain: an update runs the plan and waits for a person to approve it. |
| Detect | Drift check + notification | Finds an environment whose plan contains a pending delete or replace, before anyone runs an update. |

`terraform/server` is the demo module. With `pending_replacement = true` every plan
wants to replace the server, which is the situation these guardrails protect against.

Work in progress: setup steps and test results are added as each guardrail is verified.
