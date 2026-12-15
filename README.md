# Torque production guardrails (demo)

A small, cloud-free demo of three ways to stop a Torque environment update from
deleting or replacing production resources by surprise.

| Guardrail | Where | What it does |
|---|---|---|
| Block | `policies/block_resource_deletion.rego` | A Torque policy that fails the run at **Plan Validation** when the Terraform plan deletes or replaces a resource. |
| Approve | `blueprints/guarded-server-approval.yaml` | `auto-approve: false` on the Terraform grain: every deploy and update runs the plan and waits for a person to approve it. |
| Detect | Drift check + notification | Finds an environment whose plan has pending changes, and emails you, before anyone runs an update. |

`terraform/server` is the demo module. It creates one `terraform_data` resource, so it
needs no cloud account. With `pending_replacement = true` every plan wants to replace
the server, which is the situation these guardrails protect against.

Why this matters: in Torque, any update of a Terraform grain, including a tags-only
update, runs a full `terraform plan` and applies whatever the plan contains.

## 1. Block: a policy that denies plans with deletes

`policies/block_resource_deletion.rego` denies a plan when any resource change includes
the `delete` action. A replacement is a delete plus a create, so it is denied too.

Setup:

1. Connect the repo that holds the `.rego` file to the Torque account as a policy
   repository (Administration > Policies > repositories).
2. Create a policy from `block_resource_deletion`.
3. Set its data. `allowed_delete_types` lists resource types that may be deleted, for
   helper resources that are replaced on every run. Do not leave the list empty:
   Torque treats a policy with an empty value as invalid and does not enforce it. Use
   `["none"]` to allow none.

   ```json
   {"allowed_delete_types": ["null_resource"]}
   ```
4. Assign the policy to the production spaces and enable it.

Scoping to production: a policy applies to the spaces it is assigned to, so keep
production environments in their own spaces. Spaces without the policy are not affected.
To choose per environment instead, use `policies/block_resource_deletion_by_tag.rego`.
It protects only environments whose resources carry a given tag, or specific
environment ids. See [docs/guide.md](docs/guide.md) for the full walkthrough.

What it does not cover:

- Ending an environment. Termination does not run Plan Validation, so the policy does
  not stop a user from ending an environment.
- An intended replacement. Disable the policy, or add the type to
  `allowed_delete_types`, for that run.

## 2. Approve: a person confirms every plan

Add `auto-approve: false` to the Terraform grain (see
`blueprints/guarded-server-approval.yaml`). The grain then stops after the plan with the
status **Waiting Approval**. Approve or deny in the environment page, or by API:

```
PUT /api/spaces/{space}/environments/{environment_id}/update_v2/{grain_name}/approve
PUT /api/spaces/{space}/environments/{environment_id}/update_v2/{grain_name}/deny
```

The plan to review is in the grain's Plan log. This applies to the first deploy too.

## 3. Detect: drift check and notification

A drift check runs `terraform plan` on a deployed grain without applying it. If the plan
has anything to add, change or destroy, the grain is marked as drifted.

Setup:

1. Add this to every Terraform grain. Without it the drift check runs the plan but does
   not read its summary line, and reports no drift:

   ```yaml
   env-vars:
     - TF_CLI_ARGS_plan: "-no-color"
   ```
2. Create a notification in the space (Space settings > Notifications) for the
   **Drift Detected** event, by email, Slack, Teams or webhook.
3. Run the check: the Drift action on the grain in the environment page, or

   ```
   POST /api/spaces/{space}/environments/{environment_id}/driftcheck/{grain_name}
   {"force": false}
   ```

Scheduled drift checks are a deployment-level setting, and it is off by default. Ask
Quali to turn it on for your deployment, or call the API above from your own scheduler.

## Test results

Run on 2026-12-15. Space `guardrails-prod` has the policy; `guardrails-dev` does not.
All environments were launched with `pending_replacement = true`.

| Test | Result |
|---|---|
| Policy unit tests with OPA 0.47.0 (create, replace, allowed type, no change, destroy) | 5 of 5 as expected |
| Tag policy with OPA 0.47.0 on plans made by Terraform for AWS resources (prod replace, dev replace, in-place change, tags-only change, tag changing dev to prod, approved id, by environment id, untagged) | 9 of 9 as expected |
| Tag policy in Torque | Imported, valid and enabled; a launch in `guardrails-prod` passed it. Not run against tagged resources, because the demo module has none |
| Launch in `guardrails-prod` (plan only creates) | Plan Validation Done, deployed |
| Update in `guardrails-dev`, plain blueprint | Applied. The server was replaced (new `server_id`) |
| Same update in `guardrails-prod` | Plan Validation Error, Apply Skipped. `server_id` unchanged |
| Same update, approval blueprint | Waiting Approval. `server_id` unchanged |
| Deny the waiting update | Environment back to Active. `server_id` unchanged |
| End an environment in `guardrails-prod` | Not blocked. The environment ended |
| Drift check, grain without the `env-vars` line | Plan showed "1 to add, 1 to destroy". Drift not detected, no email |
| Drift check, grain with the `env-vars` line | Drift detected. Email arrived 8 seconds later |

The message a blocked update shows:

```
Action Denied. Plan did not comply with the following policies:
block_resource_deletion - "Blocked: the plan would REPLACE (delete and re-create)
'terraform_data.server'. Deleting or replacing resources of type 'terraform_data' is
not allowed here."
```

Not tested: a tags-only update, a scheduled drift check, and approving (rather than
denying) a waiting update of an existing environment.
