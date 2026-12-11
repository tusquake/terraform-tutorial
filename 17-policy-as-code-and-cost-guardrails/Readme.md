# Policy as Code and Cost Guardrails  🏗️

> Turn "please follow the rules" into code that reads every Terraform plan and says yes or no, and put a price tag and a budget on every change before it ships.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (the exercise only plans, it never creates anything)

## 🧠 The big idea (real-world analogy)

Think of **airport security**.

- The airport has **rules** (no liquids over 100 ml). Posting a sign is not enough.
- A **scanner** looks at every bag **before** it gets on the plane, the same way for everyone.
- The scanner does not argue. It says **pass**, **warning** or **stop**.
- Some rules are **soft** (a human can wave a bag through with a reason). Some are **hard** (never).
- Behind the scanner there is a **second wall**: even if a bag gets past, the plane's own door checks (organization policy in the cloud).
- And the airline watches **fuel costs** so a surprise bill does not ruin the month (cost estimates and budgets).

| Real world | Terraform |
|---|---|
| Written rules | Company standards |
| Bag scanner | Policy engine (OPA/conftest, Sentinel) reading the plan |
| The bag | The **plan JSON** (`terraform show -json`) |
| Pass, warning, stop | allow, `warn`, `deny` |
| Second wall at the plane door | Organization Policy in GCP (runtime) |
| Fuel cost estimate | Infracost in the pull request |
| Monthly fuel budget alert | GCP budget |

> ⚠️ **Where the analogy breaks:** an airport scanner sees the real bag. A policy on a plan sees only what Terraform **knows** at plan time. Values that are only known after apply (`known after apply`) are invisible. Policies on plans are a strong gate, not a complete one.

## 🤔 Why does this matter at scale?

- 30 teams, 30 ideas of "secure bucket". Reviewers cannot read every plan. Rules live in someone's head, and that person goes on holiday.
- A public bucket reaches production because the one reviewer who knew the rule was not on the PR.
- A change adds 40 large VMs. Nobody notices until the invoice arrives.
- A security audit asks "prove that no bucket is public". You can only answer with "we think so".
- Teams get blocked by a central security team that reviews each PR by hand. Everything slows down.

Policy as code gives **fast, consistent, auditable** decisions, with **no human in the happy path**.

## ⚡ In one minute

- A **plan** can be exported as JSON: `terraform show -json tfplan`.
- A **policy engine** (OPA with conftest, or Sentinel) reads that JSON and applies rules.
- Run it in CI after `plan`. A `deny` stops the merge.
- **Static scanners** (checkov, trivy) read your `.tf` files. Plan-based policies read the **resolved** result (after variables, modules and loops). Use both.
- **Organization Policy** enforces the same rules **at the cloud**, even if someone bypasses Terraform.
- **Infracost** shows the monthly cost change in the PR. **Budgets** alert when real spend grows.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Policy as code** | Rules written as code, tested and versioned like software. |
| **OPA** | Open Policy Agent. A general policy engine. Rules are written in Rego. |
| **Rego** | OPA's policy language. |
| **conftest** | A command-line tool that runs Rego policies on files like plan JSON. |
| **Sentinel** | HashiCorp's policy language, used in HCP Terraform and Terraform Enterprise. |
| **Enforcement level** | How strict a rule is: advisory (info), soft-mandatory (overridable), hard-mandatory (never). |
| **Plan JSON** | The machine-readable form of a plan. |
| **Guardrail** | A rule that keeps people safe without stopping them from working. |
| **Organization Policy** | A GCP service that blocks certain settings across org, folder or project. |
| **Infracost** | A tool that estimates cloud cost from Terraform code or plans. |
| **Budget** | A GCP setting that alerts when spend crosses a threshold. |
| **Shift left** | Finding problems earlier (at PR time) instead of later (in production). |

## 🛠️ Before you start

This module **assumes you already know**:

- Terraform plans, saved plans (`-out`) and reading them.
- Module 16 (testing) and a rough idea of CI (module 18 builds the full pipeline).
- JSON basics. You do **not** need to know Rego beforehand.

You need Terraform `>= 1.9` and `jq`. Optional: `conftest` and `opa` (to run the Rego), and `infracost` (needs a free API key). You can read the whole module without them.

💰 **Cost:** free. The exercise only runs `terraform plan`. It creates nothing. The plan needs **some** access token so the Google provider starts, but it makes no real calls for new resources. We use a dummy token.

Folder map:

```text
17-policy-as-code-and-cost-guardrails/
  main.tf  variables.tf  versions.tf    <- 3 buckets (1 good, 2 bad) and an optional budget
  policy/storage.rego                   <- the rules
  policy/storage_test.rego              <- tests for the rules
```

## 1. Three layers of guardrails

```text
  your .tf files  --->  [1. static scan]       checkov, trivy       (reads code)
        |
        v
  terraform plan  --->  [2. plan policy]       OPA/conftest, Sentinel (reads the resolved plan)
        |
        v
  terraform apply --->  [3. cloud policy]      Organization Policy   (reads the API call)
```

| Layer | Sees | Strength | Weakness |
|---|---|---|---|
| Static scan | Raw code | Fast, no credentials, easy | Cannot see values built from variables, modules and loops |
| **Plan policy** | The plan with everything resolved | Exact values, knows create/update/delete | Cannot see values unknown until apply |
| Cloud policy | Every API call, from any tool | Cannot be bypassed from the console | Error comes late, with less friendly messages |

A mature setup uses all three. Layer 2 gives the **friendly feedback** in the PR. Layer 3 is the **safety net**.

## 2. The plan JSON

```bash
terraform plan -out=tfplan
terraform show -json tfplan > plan.json
```

The part policies care about is `resource_changes`:

```json
{
  "resource_changes": [
    {
      "address": "google_storage_bucket.bad_public",
      "type": "google_storage_bucket",
      "change": {
        "actions": ["create"],
        "before": null,
        "after": {
          "location": "US-CENTRAL1",
          "uniform_bucket_level_access": false,
          "public_access_prevention": "inherited",
          "labels": null
        }
      }
    }
  ]
}
```

- `address`: the resource's name in your config.
- `type`: what kind of resource it is.
- `change.actions`: `["create"]`, `["update"]`, `["delete"]`, `["no-op"]`, or `["delete","create"]` (a **replace**).
- `change.after`: what the resource will look like. This is what you check.
- `change.after_unknown`: which fields are not known yet. Policies must handle "unknown" safely.

Try jq first to feel the data:

```bash
jq -r '.resource_changes[] | select(.type=="google_storage_bucket") | select(.change.after.uniform_bucket_level_access != true) | .address' plan.json
```

That prints the buckets that break the rule. A policy engine is just a nicer, testable, shareable way to write this.

> ⚠️ The plan JSON can contain **secret values** (module 09 explains). Treat it like a secret file: short-lived artifact, restricted access, never a public log.

Other useful top-level keys: `configuration` (the code structure, including module calls), `prior_state`, `planned_values`, `variables`. Check the plan JSON documentation for the format version your Terraform uses.

## 3. A first policy in Rego, step by step

OPA's language is called Rego. It looks strange for one hour, then it is simple. A rule says: "this message exists **if** all these lines are true".

```rego
package main

import rego.v1

deny contains msg if {
	some rc in input.resource_changes
	rc.type == "google_storage_bucket"
	rc.change.after.uniform_bucket_level_access != true
	msg := sprintf("%s: uniform_bucket_level_access must be true", [rc.address])
}
```

Read it like a sentence:

- `package main`: conftest looks in package `main` by default.
- `import rego.v1`: use the modern syntax (`if`, `contains`, `in`). It is safe in current OPA and conftest versions.
- `deny contains msg if { ... }`: "add `msg` to the set `deny` if the body is true".
- `some rc in input.resource_changes`: try **every** resource change. `input` is the plan JSON.
- The next two lines are **filters**. If any line is false, this `rc` is skipped.
- `msg := sprintf(...)`: build the message, naming the resource.

If the set `deny` ends up empty, the plan passes. Each message in it is one violation.

### The real policy in this folder

```rego
changing_buckets contains rc if {
	some rc in input.resource_changes
	rc.type == "google_storage_bucket"
	some action in rc.change.actions
	action in {"create", "update"}
}
```

A helper: "buckets that are being created or updated". Deleting a bucket should not trigger "must have labels". Then the rules use it:

```rego
deny contains msg if {
	some rc in changing_buckets
	rc.change.after.public_access_prevention != "enforced"
	msg := sprintf("%s: public_access_prevention must be 'enforced'", [rc.address])
}

deny contains msg if {
	some rc in changing_buckets
	not upper(rc.change.after.location) in allowed_locations
	msg := sprintf("%s: location %s is not in the allowed list", [rc.address, rc.change.after.location])
}
```

- The location rule uses a **set** of allowed values defined once at the top (`allowed_locations`). Change the list in one place.
- `upper(...)` makes the comparison case-insensitive (`us-central1` and `US-CENTRAL1` are the same place).
- A missing label rule loops over the required labels and denies each missing one.

And a **warning** (does not fail the run):

```rego
warn contains msg if {
	some rc in input.resource_changes
	"delete" in rc.change.actions
	msg := sprintf("%s: will be destroyed (actions: %v)", [rc.address, rc.change.actions])
}
```

Use `warn` for "a human should look". Use `deny` for "this must not merge".

### Policies need tests

`policy/storage_test.rego` feeds small fake plans into the rules. A test is a rule whose name starts with `test_`:

```rego
test_wrong_region_is_denied if {
	bad := json.patch(good_plan, [{"op": "replace", "path": "/resource_changes/0/change/after/location", "value": "EUROPE-WEST1"}])
	count(deny) == 1 with input as bad
}
```

- Start from a **good** plan and change one thing. The test proves that exact change is caught, and nothing else.
- `with input as bad` swaps the input for the test.
- Run the tests with `conftest verify -p policy` (or `opa test policy/`).

## 4. Running it

```bash
conftest test --policy policy plan.json
```

You should get one line per violation, in a shape like:

```text
FAIL - plan.json - main - google_storage_bucket.bad_public: uniform_bucket_level_access must be true
FAIL - plan.json - main - google_storage_bucket.bad_public: public_access_prevention must be 'enforced'
FAIL - plan.json - main - google_storage_bucket.bad_public: missing required label 'owner'
FAIL - plan.json - main - google_storage_bucket.bad_public: missing required label 'cost_center'
FAIL - plan.json - main - google_storage_bucket.bad_region: location ASIA-SOUTHEAST1 is not in the allowed list
```

The exact format depends on your conftest version. The `good` bucket produces no line. conftest exits **non-zero** when there is a `deny`, so CI stops.

**Where do the policies live?**

- In a **central repository** owned by the platform or security team, versioned with tags.
- Teams pull them in CI (`conftest pull` can fetch policies from a git repo or an OCI registry; check the docs).
- Changes to policies go through review and **have tests**.

## 5. Sentinel, and policy in HCP Terraform

**Sentinel** is HashiCorp's policy language. It runs inside **HCP Terraform** and Terraform Enterprise, between plan and apply. It reads the plan through imports such as `tfplan/v2`. Each policy has an **enforcement level**:

| Level | Meaning |
|---|---|
| advisory | Failure is logged. The run continues. |
| soft-mandatory | Failure stops the run. Someone with the right permission can override. |
| hard-mandatory | Failure stops the run. No override. |

A tiny Sentinel idea (shape only; the exact imports and helpers are in the Sentinel docs):

```text
# Every bucket must have uniform access
main = rule { all buckets as _, b { b.change.after.uniform_bucket_level_access is true } }
```

HCP Terraform also supports **OPA** policies, so you can use Rego there as well. The choice:

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| conftest in your CI | Free, works anywhere, any CI | You build the plumbing and the override process | Self-managed CI, mixed tooling |
| Sentinel (HCP Terraform / Enterprise) | Built into the run, enforcement levels, overrides, policy sets | Paid platform, HashiCorp-only language | You already use HCP Terraform |
| OPA in HCP Terraform | Same Rego everywhere | Paid platform | You want one policy language across tools |
| Cloud Organization Policy only | Cannot be bypassed | Late feedback, limited rule types | Always, as the safety net |

Check the current HCP Terraform and Sentinel documentation for features and pricing, since plans change.

## 6. Organization policy: the second wall

Plan policy protects you from **Terraform changes you review**. It does not stop a person with console access. **Organization Policy** (a GCP service) does.

Useful constraints (names are in the docs, check them before use):

- `storage.publicAccessPrevention` and `storage.uniformBucketLevelAccess` for buckets.
- `iam.disableServiceAccountKeyCreation` for service account keys.
- `gcp.resourceLocations` for allowed regions.
- `compute.vmExternalIpAccess` to block public VM IPs.
- `iam.allowedPolicyMemberDomains` to keep outsiders away.

Good practice: write the **same rule twice**, once as a friendly plan policy (fast feedback in the PR, with a clear message) and once as an organization policy (cannot be bypassed). When they disagree, the cloud wins, so keep them in sync. Module 11 sets organization policies in the landing zone, module 14 shows the Terraform shape.

You can also dry-run an organization policy to see what it **would** block before it is enforced (check the docs for dry-run mode).

## 7. Cost guardrails

Policy says what **may** be built. Cost guardrails say what it **will cost**.

### Infracost in pull requests

Infracost reads your Terraform and the cloud price list, and shows the monthly estimate. In a pull request it shows the **difference**:

```bash
infracost breakdown --path . --format json --out-file base.json   # on the main branch
infracost diff --path . --compare-to base.json                    # on the PR branch
```

A typical PR comment says "this change adds about $120 per month, mostly from 4 new VMs". Reviewers then ask "do we need 4?" before it exists.

What to know:

- It needs a (free) API key and downloads prices from a pricing API. Check the Infracost docs for what leaves your machine.
- Estimates cover **fixed** prices well (VMs, disks, IPs) and **usage-based** prices badly (egress, requests, storage growth). Add a usage file for better numbers.
- You can set **cost policies**: fail the PR if the monthly increase is above a number, or if a single resource is above a number. Combine with a human override.

### Budgets (the runtime check)

```hcl
resource "google_billing_budget" "monthly" {
  count = var.billing_account_id == null ? 0 : 1

  billing_account = var.billing_account_id
  display_name    = "${var.project_id}-monthly"

  budget_filter {
    projects = ["projects/${var.project_number}"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = tostring(var.monthly_budget_usd)
    }
  }

  threshold_rules { threshold_percent = 0.5 }
  threshold_rules { threshold_percent = 0.9 }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }
}
```

- `count` makes it optional, so the folder still plans without billing access.
- Alerts at 50%, 90% and a **forecast** of 100%. The forecast warns **before** you go over.
- **A budget only alerts. It does not stop spending.** To act automatically, send budget notifications to Pub/Sub and let a function react (for example, disable billing on a sandbox project). That is powerful and dangerous. Test it on a throwaway project first.
- Creating a budget needs rights on the **billing account**, which is often a separate team. Plan for that in your landing zone.

### Other cost levers in code

- **Labels** (`cost_center`, `owner`, `env`) enforced by policy, so billing exports can be split by team.
- **Allowed machine types** and sizes through a policy list. Block GPU or very large machines without an exception.
- **Quotas** at project level to cap the worst case.
- **TTL labels** on sandboxes and a cleanup job.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Review by humans only | Flexible. | Slow, inconsistent, does not scale. | Tiny teams |
| Static scanners (checkov, trivy) | Easy start, big rule libraries. | Blind to resolved values. Noise. | Day one in every repo |
| **Plan policy with OPA/conftest** | Exact values, custom company rules, testable. | You own the rules and the plumbing. | Default for platform teams |
| Sentinel / HCP Terraform policy sets | Built in, enforcement levels, central. | Paid platform, lock-in. | You run HCP Terraform |
| Organization Policy | Unbypassable. | Limited rules, late errors. | Always |
| Strict `deny` everywhere | Safe. | Teams get blocked and work around you. | Only for truly critical rules |
| `warn` first, `deny` later | Smooth rollout. | Needs follow-through. | Every **new** rule |

### Failure modes and blast radius

- **A bad policy blocks everyone.** One typo in a central rule stops 30 teams' pipelines. Mitigation: tests, staged rollout (`warn` for two weeks, then `deny`), versioned policy releases, a fast revert path.
- **Policy bypass:** someone applies from a laptop, or an admin skips the check. Mitigation: only the pipeline identity can apply (module 18), plus organization policy.
- **Unknown values:** the value is `known after apply`, the rule sees nothing and passes. Mitigation: decide per rule whether unknown means fail, and rely on cloud policy for the rest.
- **Stale rules:** the provider adds a new attribute or renames one. The policy silently stops matching. Mitigation: tests that use real plan JSON, and a periodic review.
- **Exception sprawl:** every team has an exception. Mitigation: exceptions are code (an allow list in the policy repo) with an owner and an expiry date.
- **Cost estimate wrong:** treated as a bill. Mitigation: call it an estimate. Use the budget for the truth.

### Limits

- Plan policies see **one plan at a time**. They cannot see the whole company. For portfolio-level checks use a cloud asset inventory and Cloud Asset or Security Command Center tooling.
- Large plan JSON files can be big and slow. Keep stacks small (module 19).
- Not every resource attribute is visible or reliable at plan time.
- The plan JSON format version can change. Pin your Terraform and test policies on upgrades.

### Security

- Plan JSON may hold secrets. Treat it as sensitive in CI artifacts.
- The policy repository is a **high-value target**: an attacker who can edit a policy can allow anything. Protect it with code owners and review.
- Policies about IAM should flag the dangerous roles and public principals (`allUsers`, `allAuthenticatedUsers`) from module 14.
- Run policy in the **plan** job, with the read-only identity, so it works for every PR including forks.

### Cost of the guardrails themselves

- Cheap to run (seconds in CI). The real cost is **people time** to write, test and own rules.
- Infracost has a free tier and paid plans; check current terms.

### Anti-patterns

- Policies without tests.
- Policies that nobody owns.
- Turning on 200 checks on day one and teaching everyone to ignore red.
- Using `deny` for things that are only a preference.
- One central team approving every PR "because policy cannot decide".
- No override path for real emergencies (teams then bypass the whole pipeline).
- Relying on plan policy and nothing at the cloud.
- Treating a budget as a hard stop.

### What big teams do

- A **policy repo** with versioned releases, tests, code owners and a changelog.
- A rollout ladder per rule: advisory, then soft, then hard.
- Plan policy in CI **and** organization policy in the cloud for the critical rules.
- **Exceptions as code:** time-limited, reviewed, visible.
- Infracost (or similar) in every PR for stacks with real spend, plus budgets and anomaly alerts per project.
- A dashboard of **violations over time**, so the policy team sees which rules cause friction.

## 🧪 Hands-on

Free and local. If you do not have `conftest`, steps 1 to 3 still work with `jq` only.

1. **Init and create a plan** (no cloud calls are made for new resources, so a dummy token is enough):

   ```bash
   terraform init
   GOOGLE_OAUTH_ACCESS_TOKEN=dummy terraform plan -out=tfplan
   ```

   ✅ You should see `Plan: 3 to add, 0 to change, 0 to destroy.` (the budget is skipped because `billing_account_id` is null).

   **What just happened?** Terraform worked out three buckets it would create. The dummy token lets the provider start. Nothing exists in any cloud.

2. **Export the plan to JSON and look at it:**

   ```bash
   terraform show -json tfplan > plan.json
   jq '.resource_changes[] | {address, actions: .change.actions}' plan.json
   ```

   ✅ You should see three buckets with `"create"`.

3. **Hunt violations with jq** (a taste of what the policy does):

   ```bash
   jq -r '.resource_changes[] | select(.change.after.public_access_prevention != "enforced") | .address' plan.json
   ```

   ✅ You should see `google_storage_bucket.bad_public`.

4. **Run the policy tests** (needs conftest):

   ```bash
   conftest verify --policy policy
   ```

   ✅ You should see all tests pass.

5. **Run the policy on the plan:**

   ```bash
   conftest test --policy policy plan.json
   ```

   ✅ You should see **5 failures**: four for `bad_public` (uniform access, public access prevention, two missing labels) and one for `bad_region` (location). `good` is clean. The command exits non-zero.

   **What just happened?** The policy walked every resource change and collected the broken rules. In CI, that exit code would block the merge.

6. **Fix the code and watch it pass.** In `main.tf`, fix `bad_public` (set uniform access to `true`, public access prevention to `"enforced"`, add `owner` and `cost_center` labels) and change `bad_region` to `US-EAST1`. Re-plan, re-export, re-run:

   ```bash
   GOOGLE_OAUTH_ACCESS_TOKEN=dummy terraform plan -out=tfplan
   terraform show -json tfplan > plan.json
   conftest test --policy policy plan.json
   ```

   ✅ You should see all tests passed, exit code 0.

7. **Add a rule yourself.** Goal: deny any bucket that has versioning turned off. First add a test to `policy/storage_test.rego` (copy `test_wrong_region_is_denied` and patch `/resource_changes/0/change/after/versioning` instead). It fails. Then add the `deny` rule to `policy/storage.rego`. The test now passes. Finally, check what the plan shows for `versioning` on our buckets (jq it), and fix the buckets that break the new rule. This is the normal flow of policy work: **test first**.

8. **Optional: cost.** If you have Infracost and an API key: `infracost breakdown --path .` shows a price table. Storage buckets are mostly usage-based, so the estimate will be close to zero. Try it on a folder that has VMs, such as module 13.

## 🧹 Clean up

```bash
rm -rf tfplan plan.json .terraform .terraform.lock.hcl
```

✅ Nothing was created in any cloud, so there is nothing to destroy. Remove the plan files, because they can hold values you would not want to leave around.

## ⚠️ Common mistakes

1. Writing policy against the `.tf` text instead of the plan JSON (or the reverse) without knowing the difference.
2. Forgetting that `delete` actions have `after = null`, and crashing the rule.
3. Not handling labels that are `null` (a resource with no labels at all).
4. Letting a rule run on resources that are only being **read** or **deleted**.
5. Rolling out a new `deny` without a `warn` period.
6. No tests for the policies.
7. Case-sensitive comparisons on locations (`us-central1` vs `US-CENTRAL1`).
8. Uploading `plan.json` as a public CI artifact.
9. Forgetting provider **default labels**: they appear in `labels_all` style fields rather than `labels`. Check what your provider version exposes and write the rule against the right field.
10. Treating the Infracost estimate as a bill.

## ✅ Check yourself

**Practitioner**

1. What command turns a saved plan into something a policy engine can read?

<details><summary>Answer</summary>
`terraform show -json tfplan`. The `resource_changes` array has the address, type, actions and the `after` values.
</details>

2. Why do the rules loop over `changing_buckets` and not over every resource change?

<details><summary>Answer</summary>
Deleted resources have no `after` values, and read-only or no-op changes should not be judged. The helper limits rules to create and update actions on buckets.
</details>

3. What is the difference between `deny` and `warn` in conftest?

<details><summary>Answer</summary>
`deny` failures make conftest exit non-zero and stop the pipeline. `warn` prints a message but passes (unless you configure conftest to fail on warnings).
</details>

4. A budget is at 100% of spend. What happens to your resources?

<details><summary>Answer</summary>
Nothing. A budget only sends alerts. To act, you must wire notifications to automation yourself.
</details>

**Architect**

5. 30 teams, one central policy set. How do you roll out a new rule without a revolt?

<details><summary>Answer</summary>
Publish it as a **warn** in a new policy version. Announce it, share the dashboard of who violates it, give a deadline, then promote it to **deny**. Provide a fix guide and an exception path (time-limited, in code). Keep a quick revert. Test the rule on real plan JSON from several teams first.
</details>

6. How do you guarantee nobody can create a public bucket, even without Terraform?

<details><summary>Answer</summary>
Layered controls: the module sets `public_access_prevention = "enforced"`, the plan policy denies anything else, and the Organization Policy constraint blocks public buckets at the API for everyone. Add audit log alerts for attempts, and restrict who can change the organization policy itself.
</details>

## 🎤 Interview questions

<details><summary>1. Why check the plan instead of the code?</summary>

The plan has everything resolved: variables, modules, loops, defaults. It also tells you the action (create, update, delete, replace), which static scans cannot know.
</details>

<details><summary>2. What are the limits of plan-based policies?</summary>

They cannot see values known only after apply, they do not stop changes made outside Terraform, and provider schema changes can quietly break rules. Combine them with cloud policy and tests.
</details>

<details><summary>3. OPA or Sentinel?</summary>

OPA is open, general and runs anywhere (conftest in CI). Sentinel is tightly integrated with HCP Terraform with enforcement levels. If you use HCP Terraform, both work (it supports OPA too). If not, OPA.
</details>

<details><summary>4. How do you handle exceptions to a policy?</summary>

As code: an allow list in the policy repo with owner, reason and expiry, approved by the policy owners. Never by disabling the check for the whole repo.
</details>

<details><summary>5. How do you control cloud cost with Terraform?</summary>

Estimate in the PR (Infracost), restrict allowed sizes and require labels through policy, set quotas, create budgets with forecast alerts, and clean up sandboxes with TTL labels.
</details>

<details><summary>6. A policy keeps blocking a legitimate change in production at 2 a.m. What is your process?</summary>

An emergency override with a record (soft-mandatory in Sentinel, or an approved exception in the policy repo), then a follow-up to fix either the code or the rule. If the design has no override path, teams will bypass the pipeline, which is worse.
</details>

## 📚 Official docs

- `terraform show` and the JSON output format: https://developer.hashicorp.com/terraform/internals/json-format
- Open Policy Agent policy language: https://www.openpolicyagent.org/docs/latest/policy-language/
- conftest: https://www.conftest.dev/
- Sentinel: https://developer.hashicorp.com/sentinel
- Policy enforcement in HCP Terraform: https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement
- Organization Policy Service: https://cloud.google.com/resource-manager/docs/organization-policy/overview
- Infracost: https://www.infracost.io/docs/
- Cloud Billing budgets: https://cloud.google.com/billing/docs/how-to/budgets
- checkov: https://www.checkov.io/  |  trivy: https://trivy.dev/

**Previous:** [16-testing-terraform](../16-testing-terraform/Readme.md)  |  **Next:** [18-cicd-and-drift-detection](../18-cicd-and-drift-detection/Readme.md)
