# Walkthrough: protect production environments in Torque

This guide sets up three guardrails, in the order we suggest rolling them out.
Each step ends with a way to check that it works.

Background, in one paragraph: in Torque, every update of a Terraform grain runs a full
`terraform plan` and applies everything in it. That includes a tags-only update. If the
plan contains a resource that "must be replaced", the resource is deleted and re-created,
whatever the reason for the update was. The guardrails below stop that, ask a person
first, or warn you ahead of time.

| Step | Guardrail | Effect |
|---|---|---|
| 1 | Block policy | A plan that deletes or replaces a resource fails before anything is applied |
| 2 | Approval | A person reviews the plan before it is applied |
| 3 | Drift check and notification | You get a message when an environment has a pending change, before anyone updates it |

## Step 1. Block plans that delete resources

A Torque policy is a Rego file. Torque runs it at the **Plan Validation** step, after
`terraform plan` and before `terraform apply`. If the policy returns a `deny` message,
the run stops and nothing is applied.

### 1.1 Pick the policy

| File | Protects | Use when |
|---|---|---|
| `policies/block_resource_deletion_by_tag.rego` | Environments whose resources carry a given tag | You want to choose per environment, by a tag such as `Environment = prod`, or by environment id |
| `policies/block_resource_deletion.rego` | Every environment in the spaces the policy is assigned to | Production has its own spaces, or as a safety net next to the first one |

How the tag version knows which environment it is looking at: the policy only sees the
Terraform plan. Torque adds its tags to every taggable cloud resource, so the plan
carries them. For example, on an AWS instance:

```
tags = {
    "Environment"           = "prod"
    "torque-environment-id" = "aBcD1234eFgH"
    "torque-blueprint-name" = "my-blueprint"
    "torque-space-name"     = "my-space"
    ...
}
```

One tagged resource in the plan marks the whole plan as protected, including resources
that cannot have tags. The policy looks at the tags before and after the change, so an
update that itself changes the tag to the protected value is covered.

Environment labels are not part of the plan, so a plan policy cannot read them. Use a
tag.

### 1.2 Add the policy to Torque

1. Copy the `.rego` file into a git repository that Torque can read.
2. In Torque, open the account **Policies** page, add that repository as a policy
   repository, and import the file. Torque creates a policy from it.
3. Fill in the policy data (next section).
4. Choose the spaces the policy applies to. The tag version can be assigned to all
   spaces, because it does nothing in environments without the tag.
5. Enable the policy and check that Torque shows it as valid.

### 1.3 Policy data

For `block_resource_deletion_by_tag`:

```json
{
  "protect_tag_key": "Environment",
  "protect_tag_values": ["prod"],
  "allowed_delete_types": ["null_resource"],
  "approved_environment_ids": ["none"]
}
```

| Key | Meaning |
|---|---|
| `protect_tag_key` | The tag to look for |
| `protect_tag_values` | Values that mean "protected" |
| `allowed_delete_types` | Resource types that may always be deleted or replaced. Use it for helper resources that are replaced on every run |
| `approved_environment_ids` | Environments that are allowed to delete, for a planned replacement (section 1.5) |

To protect specific environments instead of a tag value, use the environment id:

```json
{
  "protect_tag_key": "torque-environment-id",
  "protect_tag_values": ["aBcD1234eFgH", "iJkL5678mNoP"],
  "allowed_delete_types": ["null_resource"],
  "approved_environment_ids": ["none"]
}
```

Important: Torque treats a policy with an empty value as invalid, and an invalid policy
is not enforced. Never leave a list empty. Write `["none"]` instead.

### 1.4 Check that it works

Try it in a non-production space first:

1. Set `protect_tag_values` to a value your test environment has.
2. Make a change that forces a replacement and update the environment.
3. The grain should stop at **Plan Validation** with:

   ```
   Action Denied. Plan did not comply with the following policies:
   block_resource_deletion_by_tag - "Blocked: this environment is protected
   (Environment = prod) and the plan would REPLACE (delete and re-create)
   'aws_instance.web'."
   ```
4. **Apply** shows as Skipped and the resource is unchanged.

In a run without any policy, the Plan Validation step shows as Skipped and its log says
"Terraform plan's policy validation is not configured."

You can also test a policy on your own machine with [OPA](https://www.openpolicyagent.org/)
0.47 and a plan file:

```
terraform plan -out plan.bin
terraform show -json plan.bin > plan.json
opa eval -d policies/block_resource_deletion_by_tag.rego -d data.json -i plan.json "data.torque.terraform_plan.deny"
```

### 1.5 When a replacement is intended

Add the environment id to `approved_environment_ids`, run the update, then remove the id.
Only people who can edit policies can do this, so it works as an approval step for
destructive changes.

### 1.6 Limits

- The policy can only allow or deny. It cannot pause a run and ask for approval.
- Ending an environment does not run Plan Validation. The policy does not stop it.
- A plan in which no resource has tags is not protected by the tag version. Assign the
  space version to production spaces to cover that case.
- After you change a `.rego` file in git, sync the policy in Torque and save its data
  again. Then check that it is still valid.

## Step 2. Ask a person before applying

Add `auto-approve: false` to the Terraform grain in the blueprint:

```yaml
grains:
  server:
    kind: terraform
    spec:
      auto-approve: false
      ...
```

From then on, every deploy and every update of that grain runs the plan and stops with
the status **Waiting Approval**. Read the plan in the grain's log, then approve or deny
in the environment page. A denied update applies nothing.

By API:

```
PUT /api/spaces/{space}/environments/{environment_id}/update_v2/{grain_name}/approve
PUT /api/spaces/{space}/environments/{environment_id}/update_v2/{grain_name}/deny
```

Limits:

- It is a blueprint setting for the grain. It cannot depend on a tag or on what the plan
  contains: every plan waits, including harmless ones.
- A bulk update of many environments then needs one approval per environment.

For that reason we suggest the block policy (step 1) as the main protection, and
approval for the few grains where a person should always look first.

## Step 3. Get notified about pending changes

A drift check runs `terraform plan` on a deployed grain and applies nothing. If the plan
has something to add, change or destroy, Torque marks the grain as drifted and sends the
**Drift Detected** notification. An environment that would replace a server on its next
update shows up here, before anyone runs that update.

1. Add this to every Terraform grain. Without it the check runs but reports no drift:

   ```yaml
   env-vars:
     - TF_CLI_ARGS_plan: "-no-color"
   ```
2. In the space, create a notification for the **Drift Detected** event. The target can
   be email, Slack, Teams or a webhook.
3. Run a check from the grain's menu in the environment page, or by API:

   ```
   POST /api/spaces/{space}/environments/{environment_id}/driftcheck/{grain_name}
   {"force": false}
   ```

The notification is sent on every check that finds drift, whoever started the check. It
does not depend on scheduling. Scheduling only decides whether Torque runs the checks by
itself: that is a setting of the Torque deployment and is off by default. Ask Quali to
turn it on, or call the API above from your own scheduler.

## Suggested rollout

1. Add the `env-vars` line and the notification, and run a drift check on the important
   environments. Fix the Terraform code of any environment that reports a replacement.
2. Enable the block policy in one test space, then in production.
3. Add `auto-approve: false` where a person should always review.
