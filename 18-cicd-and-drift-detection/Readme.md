# CI/CD and Drift Detection for Terraform  🏗️

> Run Terraform from a pipeline instead of laptops: plan on every pull request, apply only the reviewed plan after merge, log in without keys, and check every morning that the cloud still matches the code.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~70 min | **Cost:** free for the local exercise (the optional GCP bootstrap creates only identities, which are free)

## 🧠 The big idea (real-world analogy)

Think of **a restaurant kitchen with a ticket system**.

- Cooks do not shout orders at each other. Orders go on **tickets** (pull requests).
- The head chef **reads the ticket** and sees exactly what will be cooked (the plan) before the stove is lit.
- Only **one cook at a time** uses a station (state locking). Two cooks at one pan make a mess.
- The kitchen door has a **badge reader**: staff get a badge for their shift only (short-lived credentials), not a copy of the master key.
- Every morning someone **walks through the kitchen** and compares what is on the shelves with what the inventory sheet says (drift detection). Missing salt? Raise a ticket.

| Real world | Terraform in CI |
|---|---|
| Ticket | Pull request |
| Reading the ticket | Plan comment on the PR |
| Lighting the stove | `terraform apply` |
| One cook per station | State lock and CI concurrency groups |
| Shift badge | Workload Identity Federation token |
| Head chef signs off | Required reviewers on a GitHub Environment |
| Morning walk-through | Scheduled `plan -detailed-exitcode` |

> ⚠️ **Where the analogy breaks:** a chef sees the kitchen as it is **now**. A plan is a **snapshot**. By the time you press apply, someone else may have changed things. That is why we apply a **saved plan**, and the tool refuses a stale one.

## 🤔 Why does this matter at scale?

- Applies run from laptops. Nobody knows who applied what, with which version, from which branch.
- Two engineers apply at once. One gets a lock error, the other waits, and a third force-unlocks the state and corrupts it.
- A long-lived service account JSON key sits in a CI secret. It leaks once and stays valid for years.
- The plan that was reviewed is not the change that was applied, because the code or the cloud moved in between.
- A console edit during an outage is never written back to code. Six months later, the next apply quietly reverts it and causes the same outage again.
- A pull request from a fork reads production secrets because the workflow trigger was wrong.

## ⚡ In one minute

- **PR:** `fmt`, `validate`, `test`, then a **read-only plan** posted for reviewers.
- **Merge:** plan again, wait for a **human approval** on a protected environment, then **apply the saved plan file**.
- **Auth:** Workload Identity Federation (OIDC). **No JSON keys.** Two identities: a read-only **planner** and a powerful **applier**, usable only from the protected environment.
- **Concurrency:** one apply at a time per state. CI concurrency group plus the backend lock.
- **Drift:** a scheduled `terraform plan -detailed-exitcode`. Exit code `2` opens an issue.
- Tools: GitHub Actions (this module), Atlantis, HCP Terraform and others do the same job with different packaging.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **CI/CD** | Automatic checks (CI) and automatic delivery (CD) after a code change. |
| **Saved plan** | A plan written to a file with `-out`, applied later exactly as is. |
| **Stale plan** | A saved plan whose base state has changed. Terraform refuses to apply it. |
| **OIDC** | OpenID Connect. GitHub signs a token that says "I am job X of repo Y". |
| **WIF** | Workload Identity Federation. GCP trades that token for a short-lived credential. |
| **Environment (GitHub)** | A named target with rules, such as required reviewers and secrets. |
| **Concurrency group** | A GitHub setting: only one run in a group at a time. |
| **Drift** | The real cloud no longer matches the code or the state. |
| **Detailed exit code** | `plan -detailed-exitcode` returns 0 (no changes), 1 (error), 2 (changes). |
| **Atlantis** | A self-hosted bot that runs plan and apply from PR comments. |
| **HCP Terraform** | HashiCorp's hosted platform that runs Terraform for you (remote runs, state, policy). |

## 🛠️ Before you start

This module **assumes you already know**:

- `plan`, `apply`, `-out`, and reading plans.
- A remote backend with locking (module 03) and basic GitHub Actions syntax.
- Service accounts and IAM roles (module 14), and the idea of testing (module 16) and policy checks (module 17).

You need Terraform `>= 1.9`. For the optional bootstrap: a GCP sandbox project, `gcloud`, and an existing state bucket. For reading the workflows you need nothing more.

💰 **Cost:** the local exercise is free. The optional GCP bootstrap creates a workload identity pool, a provider and two service accounts. These cost nothing by themselves.

Folder map:

```text
18-cicd-and-drift-detection/
  versions.tf variables.tf wif.tf outputs.tf   <- one-time bootstrap: WIF + two service accounts
  github-example/workflows/
    terraform-pr.yml                           <- checks + read-only plan on pull requests
    terraform-apply.yml                        <- plan, approve, apply the saved plan after merge
    terraform-drift.yml                        <- scheduled drift detection
  drift-demo/main.tf                           <- a free, local config to practise exit codes
```

## 1. The shape of a good pipeline

```text
 Pull request                                Merge to main
 ────────────                                ─────────────
 fmt -check                                  plan -out=tfplan   (planner identity)
 init -backend=false + validate                     │
 terraform test                                     ▼
 policy checks (module 17)                   upload plan artifact
 plan (read-only identity)                          │
 post plan as a comment                             ▼
        │                                    ── human approval (Environment) ──
        ▼                                           │
 reviewers read the plan, approve            apply tfplan       (applier identity)
```

Principles:

1. **Humans review the plan**, not just the code. A one-line change can mean 40 resources replaced.
2. **The pipeline is the only way to apply** to shared environments. Humans lose write access (they keep break-glass access).
3. **What was approved is what runs.** That is the saved-plan idea.
4. **Separate identities for reading and writing.**
5. **Everything is logged.** The Actions run is your audit trail.

## 2. Logging in without keys (Workload Identity Federation)

The old way: create a service account key (a JSON file) and store it in CI secrets. It never expires. If it leaks, it works from anywhere.

The new way: **no stored secret at all**.

```text
GitHub job ──(1) asks GitHub for an OIDC token: "I am repo org/app, environment production"──▶ GitHub
GitHub job ──(2) sends token to Google STS──▶ Google checks the signature and your conditions
Google     ──(3) returns a short-lived access token for a service account──▶ job
```

Our `wif.tf` sets this up:

```hcl
resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"

  attribute_mapping = {
    "google.subject"        = "assertion.sub"
    "attribute.repository"  = "assertion.repository"
    "attribute.environment" = "assertion.environment"
    "attribute.ref"         = "assertion.ref"
    "attribute.event_name"  = "assertion.event_name"
  }

  attribute_condition = "assertion.repository == \"${var.github_repo}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}
```

Line by line:

- `attribute_mapping` copies facts from GitHub's signed token into attributes that IAM can match on.
- `attribute_condition` is a **gate on the whole provider**. A token from any other repository is rejected before any role is checked. **Always set it.** Without it, anyone's GitHub repo can try to log in to your pool.
- `issuer_uri` is GitHub's token issuer.

Then two service accounts with **different trust rules**:

```hcl
# Planner: any workflow in our repo may become it. It can only read.
member = "principalSet://iam.googleapis.com/${pool.name}/attribute.repository/${var.github_repo}"

# Applier: ONLY jobs that run inside the "production" GitHub Environment.
member = "principalSet://iam.googleapis.com/${pool.name}/attribute.environment/${var.apply_environment}"
```

- A pull request job (maybe from a branch with a malicious change) can only become the **planner**, which has `roles/viewer` plus access to the state bucket.
- Only a job inside the protected **Environment** (which needs a human approval) can become the **applier**.
- The planner needs write access to the **state bucket** only for the lock file. With `-lock=false` it would need read only, but then plans can overlap an apply. We keep locks on.

> ⚠️ The planner still **runs code from the pull request** (providers, data sources, `local-exec`, `external`). A hostile PR could read anything the planner can read. Keep the planner read-only, keep secrets out of its reach, and require approval before running workflows from first-time contributors. For repositories that accept outside forks, think hard before running plans on them at all.

In the workflow, one step does the login:

```yaml
- uses: google-github-actions/auth@v2
  with:
    workload_identity_provider: ${{ vars.GCP_WIF_PROVIDER }}
    service_account: ${{ vars.GCP_PLANNER_SA }}
```

and the job needs the permission `id-token: write` so GitHub will issue the token. Note: these are **variables**, not secrets. They are only names, not credentials.

## 3. Plan on pull request

From `terraform-pr.yml`:

```yaml
permissions:
  contents: read
  id-token: write
  pull-requests: write

concurrency:
  group: tf-plan-${{ github.ref }}
  cancel-in-progress: true
```

- `permissions` shrinks the built-in token to the minimum. Anything not listed is denied.
- `concurrency` with `cancel-in-progress: true`: a new push cancels the older plan. Safe, because **plans change nothing**.

Two jobs:

1. **checks**: `fmt -check`, `init -backend=false`, `validate`, `test`. No cloud login needed. Fast and cheap.
2. **plan**: logs in as the planner, runs `terraform plan -detailed-exitcode -out=tfplan`, then posts the text as a PR comment.

```bash
set +e
terraform plan -no-color -lock-timeout=120s -detailed-exitcode -out=tfplan > plan.txt
code=$?
if [ "$code" -eq 1 ]; then cat plan.txt; exit 1; fi
```

- `-no-color` keeps logs readable. Environment variables `TF_IN_AUTOMATION` and `TF_INPUT=false` tell Terraform it is in a pipeline and must never wait for input.
- `-lock-timeout=120s` waits for a lock instead of failing immediately.
- `-detailed-exitcode`: 0 = no changes, 2 = changes, 1 = error. Only 1 should fail the job.

Make the checks **required** in branch protection, so merge is impossible if they fail.

Tips for plan comments:

- GitHub comments have a size limit. We keep the **last 60,000 characters** of the plan. For big stacks, post a summary (counts, and the list of replaced resources) and link to the full log.
- Mask or avoid secrets. Plans can show non-sensitive values that are still private. Do not paste plans into public places.
- Highlight `must be replaced` and `will be destroyed`. A tiny script (or a policy from module 17) can turn them into a loud warning.

## 4. Apply on merge: the saved plan

From `terraform-apply.yml`, the key idea:

```yaml
jobs:
  plan:    # planner identity -> tfplan artifact
  apply:   # environment: production, needs: plan, applier identity
    environment: production
    steps:
      - run: terraform init
      - uses: actions/download-artifact@v4
      - run: terraform apply -no-color -lock-timeout=300s tfplan
```

Why a saved plan?

```text
Plain "apply":     Terraform makes a NEW plan right now, and applies it.
                   (maybe different from what the reviewer saw)

Saved plan apply:  Terraform applies EXACTLY the file. If the state changed since the
                   plan was made, it stops with an error: "Saved plan is stale".
```

So the flow is: plan on main, a person looks at the plan in the run summary, clicks approve, and the same bytes get applied.

Things to know:

- **Plan file contents are sensitive.** It can include secret values. Upload it as a private, short-lived artifact (`retention-days: 1`), never as a public release.
- The apply job must run **`init` with the same provider versions**. Commit `.terraform.lock.hcl` so both jobs use the same providers (module 01 and module 08).
- The plan is tied to the **exact Terraform version**. Pin it (`terraform_version: "1.9.8"` in our files) and bump it deliberately.
- A stale plan is a **feature**. When two merges land close together, the second apply fails safely and you re-run. Some teams add an automatic re-plan.
- The PR plan and the main-branch plan can differ (other merges happened in between). That is why we plan **again after merge**, and approve **that** plan.

### Environments and approvals

In GitHub: **Settings → Environments → production**:

- **Required reviewers**: a human must click approve before the apply job starts.
- **Deployment branches**: only `main` can deploy to this environment.
- **Wait timer** (optional): a delay for a last-minute stop.
- Environment-scoped variables and secrets.

Because the **applier identity can only be reached from this environment** (the `attribute.environment` condition in `wif.tf`), the approval is not just a polite step. It is enforced by Google. No approval, no credentials.

For several environments (dev, staging, prod), use one workflow with a matrix or reusable workflows, and one GitHub Environment per target. Dev may auto-apply, prod waits for a human.

## 5. Concurrency and locking

Two layers protect the state:

| Layer | What it does | What it cannot do |
|---|---|---|
| **Backend lock** (GCS lock object, module 03) | Stops two Terraform processes writing the same state at the same moment | Cannot order runs. A second run just fails or waits. |
| **CI concurrency group** | Queues pipeline runs for the same stack | Does not protect against a human running Terraform on a laptop |

In the apply workflow:

```yaml
concurrency:
  group: tf-apply-main
  cancel-in-progress: false
```

- `cancel-in-progress: false` is **crucial**. Cancelling a running apply can leave the state locked and resources half-created. Queue instead.
- The drift workflow uses the **same group**, so a scheduled plan never fights a real apply for the lock.
- GitHub keeps only **one pending run** per group: if three runs queue up, the middle one is dropped. That is fine for "apply the latest main", but know it.
- A group per **stack** (not one for the whole repo) lets independent stacks run in parallel. In a monorepo, use `paths` filters and a matrix of stack folders.

**Stuck lock?** If a runner crashes, the lock stays. The fix is `terraform force-unlock LOCK_ID`, only **after** you have checked that nothing is still running (look at the CI run and the lock info). Force-unlocking while an apply runs is a classic way to corrupt state. Module 21 covers the runbook.

## 6. Drift detection

**Drift** means the real world changed outside Terraform: a console edit during an incident, another tool, an auto-scaling change, a deleted resource.

`terraform-drift.yml` runs on a schedule:

```yaml
on:
  schedule:
    - cron: "0 6 * * 1-5"
  workflow_dispatch: {}
```

and does:

```bash
terraform plan -no-color -lock-timeout=300s -detailed-exitcode > drift.txt
# exit 0 -> in sync    exit 2 -> something differs    exit 1 -> error
```

If the exit code is 2, a script opens (or updates) **one** issue labeled `terraform-drift` with the plan text.

Two kinds of difference hide in that plan:

1. **Real drift:** someone changed the cloud. The plan wants to **undo** it.
2. **Pending change:** the code on `main` is ahead of what is applied (an apply was skipped or failed).

Both are worth knowing. Triage: is the cloud change right (update the code) or wrong (apply to revert)?

Useful variants:

- `terraform plan -refresh-only`: shows only **what changed in the real world** compared with state, ignoring code changes. `terraform apply -refresh-only` records those into state without changing the cloud. Use it when you decided the cloud is right and you only want to align the state (then fix the code).
- Run drift checks **per stack** and send alerts to the **owning team** (module 19 talks about ownership).
- Noise is the enemy. If a field always shows drift (labels added by another tool, autoscaler counts), fix it with `ignore_changes` or the right design (module 07), or the team will ignore the alerts.
- Drift detection needs **read access to everything** in the stack. Use the planner identity.
- Cost: a plan makes many API read calls. On big stacks it takes minutes and can hit quotas. Schedule it out of business hours and split stacks.

## 7. Other ways to run Terraform

| Option | How it works | Pros | Cons | Choose when |
|---|---|---|---|---|
| **GitHub Actions (or GitLab CI)** | Your own workflows, as in this module | Full control, one tool for everything | You build and maintain the pipeline | Teams already on GitHub, flexible needs |
| **Atlantis** | A self-hosted server. Comment `atlantis plan` and `atlantis apply` on the PR. It holds locks per directory and workspace. | Great PR experience. Free. Locking built in. | You run and secure the server. It holds powerful credentials. | You want PR-based workflow without a paid platform |
| **HCP Terraform** | Hosted runs, state, locking, variables, policy (Sentinel / OPA), run tasks, drift detection ("health" assessments), private registry | Least to build. Strong governance. | Paid tiers, platform dependency, pricing can change | You want governance with little plumbing |
| **Other platforms** (Spacelift, env0, Scalr, and others) | Similar hosted or self-hosted runners with policies and stacks | Rich features, flexible policies | Another vendor to evaluate | Large estates with special needs |
| **Cloud Build / other CI** | Same pattern in a different engine | Stays inside your cloud | Less ecosystem for PR comments | Strict "stay in GCP" teams |

Check each product's current docs and pricing. The ideas in this module (plan on PR, apply the reviewed plan, short-lived credentials, one apply at a time, scheduled drift detection) are the same everywhere.

## 🏗️ Architect's view

### Trade-offs

| Decision | Option A | Option B | Notes |
|---|---|---|---|
| Plan reuse | Apply the PR's plan file | Re-plan on main, approve, apply that | B is safer and simpler. A can be stale and needs the same base commit. |
| Auto-apply | Apply after merge, no approval | Approval on a protected environment | Auto for dev. Approval for prod. |
| Runners | GitHub-hosted | Self-hosted in your VPC | Self-hosted is needed for private endpoints. It also becomes a security asset. |
| Identity per run | One broad CI identity | Planner and applier (and per environment) | Split. It limits what a PR can do. |
| Drift response | Alert only | Auto-apply to revert | Alert first. Auto-revert is dangerous, since the "drift" may be an emergency fix. |
| Repo layout | One pipeline, all stacks | Pipeline per stack | Per stack gives smaller blast radius and faster runs (module 19). |

### Failure modes and blast radius

- **Cancelled apply:** half-applied state. Never cancel applies, and recover with the runbook in module 21.
- **Stale plan error after merge:** safe, but confusing. Add clear messages and a retry job.
- **Leaked CI credentials:** with WIF there is nothing long-lived to leak. A stolen OIDC token expires quickly, and the provider condition limits who can mint one.
- **Overbroad trust:** a missing `attribute_condition` or a wildcard member lets other repositories log in. Always pin to repository and, for apply, environment.
- **PR from a fork or a hostile branch** runs code with the planner's access. Keep the planner read-only and be careful with `pull_request_target`.
- **State bucket outage:** pipelines stop. That is a good failure (no blind changes). Keep a break-glass path.
- **Scheduled workflows get disabled:** GitHub turns off scheduled workflows after 60 days of repository inactivity (check current rules). A silent drift detector is worse than none, so alert when it has not run.
- **Runner has no network path** to private resources. Self-hosted runners solve it.

### Limits

- GitHub Actions has job and workflow time limits and a limit on comment size. Check the current docs.
- Only one pending run per concurrency group.
- Artifact storage and retention are billed or capped. Keep plan artifacts short.
- Large stacks plan slowly. Split them, or use `-target` only in emergencies (module 07 explains why).

### Security checklist

- No long-lived keys. WIF with `attribute_condition` always.
- Planner read-only. Applier only from a protected environment with required reviewers.
- Pin third-party actions to a **full commit SHA** (our examples use version tags for readability), and keep a dependency bot that updates them.
- Least-privilege `permissions:` in every workflow.
- Do not echo secrets. Mask outputs. Plan files and logs are sensitive.
- Protect the workflow files themselves with **CODEOWNERS** (module 19): whoever edits the pipeline controls production.
- Restrict who can change repo settings and environments.
- Our sandbox applier has `roles/editor`. In real life it gets a **narrow custom set** of roles per stack, because the applier is the most powerful identity in the company.

### Cost

- GitHub-hosted runners are billed per minute. Cheap checks first, so failing PRs do not pay for plans.
- Cache providers (`TF_PLUGIN_CACHE_DIR` and a cache action) to speed up `init`.
- Self-hosted runners cost infrastructure and care.
- HCP Terraform and similar tools charge per managed resource or per user. Estimate before moving.

### Anti-patterns

- Applying from laptops to shared environments.
- A JSON key in a secret.
- `apply -auto-approve` on a fresh plan after merge, without any human or policy gate in prod.
- One identity that can do everything for every PR.
- `cancel-in-progress: true` on apply jobs.
- Force-unlocking by reflex.
- Drift alerts that nobody reads.
- Pipelines that are not themselves code-reviewed.

### What big teams do

- A **reusable workflow** (or a pipeline template) owned by the platform team. Stacks call it with a few inputs.
- Plan on PR, policy checks, cost estimate, approval, apply of the saved plan, post-apply smoke test.
- Per-environment identities and per-stack state.
- Drift reports per team, with a service-level target ("drift older than 7 days gets escalated").
- A documented **break-glass** process with audit, for outages when the pipeline is down.

## 🧪 Hands-on

Two parts. Part A is free and local. Part B reads and validates the workflows and the bootstrap.

### Part A: exit codes, drift and stale plans (local, free)

1. **Go to the demo and apply once.**

   ```bash
   cd drift-demo
   terraform init
   terraform apply
   ```

   Type `yes`. ✅ You should see `Apply complete! Resources: 1 added`. It creates `app.txt`.

2. **Plan with the detailed exit code (this is what CI does).**

   ```bash
   terraform plan -detailed-exitcode
   echo "exit code: $?"
   ```

   ✅ You should see `No changes.` and `exit code: 0`.

3. **Cause drift.** Edit the file by hand:

   ```bash
   echo "version=hacked" > app.txt
   terraform plan -detailed-exitcode
   echo "exit code: $?"
   ```

   ✅ You should see the plan wants to update (or replace) `local_file.app`, and `exit code: 2`.

   **What just happened?** Terraform refreshed, saw that the real file differs from the state and the code, and said "changes needed". A CI job treats 2 as "drift found" and opens an issue.

4. **See what changed in the real world only.**

   ```bash
   terraform plan -refresh-only
   ```

   ✅ You should see the object has changed outside Terraform, with an offer to update state only.

5. **Make a saved plan and let it go stale.** First save a plan. Then move the state forward with a different apply, as if another pipeline run had merged first. Then try the old plan:

   ```bash
   terraform plan -out=tfplan
   terraform apply -auto-approve
   terraform apply tfplan
   ```

   ✅ The second command succeeds (it fixes the drift). The third fails with an error saying the **saved plan is stale**. Terraform **refused** to apply a plan that was made against an older state.

   **What just happened?** A saved plan remembers which version of the state it was built from. The second apply moved the state forward, so the old plan no longer matches reality. Applying it could do something nobody reviewed. This safety is exactly why the pipeline applies a saved plan.

6. **Fix it the CI way**: make a fresh plan and check it.

   ```bash
   terraform plan -out=tfplan
   terraform plan -detailed-exitcode; echo "exit code: $?"
   ```

   ✅ The fresh plan says `No changes.` and the exit code is 0, because the earlier apply already fixed everything. In a real pipeline you would apply this fresh plan after approval.

### Part B: read and validate the pipeline

7. **Check the workflows are valid YAML** and read them side by side:

   ```bash
   cd ..
   ruby -ryaml -e 'ARGV.each { |f| YAML.load_file(f); puts "ok #{f}" }' github-example/workflows/*.yml
   ```

   ✅ You should see `ok` for three files. (`actionlint`, if you have it, gives a much deeper check.)

   Find in the files: the `permissions` blocks, the two `concurrency` groups, `environment: production`, and the `-detailed-exitcode` handling.

8. **Validate the bootstrap code.**

   ```bash
   terraform init -backend=false
   terraform validate
   ```

   ✅ You should see `Success! The configuration is valid.`

9. **Optional: plan the bootstrap in your sandbox** (creates nothing). Use any existing bucket name for the state bucket:

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID -var github_repo=YOUR_ORG/YOUR_REPO -var state_bucket=YOUR_STATE_BUCKET
   ```

   ✅ You should see a pool, a provider, two service accounts, and the IAM members that bind them. Read the `attribute_condition` and the two `principalSet` members.

   Applying it is optional and not needed for the rest of the course. If you do, put the three outputs into GitHub **variables** named `GCP_WIF_PROVIDER`, `GCP_PLANNER_SA` and `GCP_APPLIER_SA`.

## 🧹 Clean up

Local demo:

```bash
cd drift-demo
terraform destroy
cd ..
rm -rf drift-demo/.terraform drift-demo/.terraform.lock.hcl drift-demo/tfplan drift-demo/terraform.tfstate* drift-demo/app.txt .terraform .terraform.lock.hcl
```

✅ You should see `Destroy complete!` and no leftover files. If you applied the bootstrap in Part B, run `terraform destroy` with the same `-var` flags in this folder. Workload identity pools and providers are **soft-deleted** for a while, so recreating with the same id right away may fail. Pick new ids if you need to repeat.

## ⚠️ Common mistakes

1. Storing a JSON key in CI secrets.
2. Missing `attribute_condition`, so any GitHub repository can try your pool.
3. Forgetting `id-token: write`, so the OIDC token is never issued.
4. `cancel-in-progress: true` on an apply workflow.
5. Applying a fresh plan after merge with no approval for production.
6. Not committing `.terraform.lock.hcl`, so the plan and apply jobs use different providers.
7. Different Terraform versions in plan and apply jobs.
8. Uploading the plan file as a long-lived or public artifact.
9. Treating exit code 2 as a failure in the PR plan job (it only means "there are changes").
10. Drift jobs that overlap real applies (no shared concurrency group).
11. Force-unlocking without checking for running jobs.
12. Using `pull_request_target` and then checking out and running the PR's code with secrets.

## ✅ Check yourself

**Practitioner**

1. What does `terraform plan -detailed-exitcode` return and why do pipelines use it?

<details><summary>Answer</summary>
0 means no changes, 1 means error, 2 means changes are needed. A pipeline can tell "in sync" from "drift or pending changes" without parsing text.
</details>

2. Why apply a saved plan file instead of running `apply` again?

<details><summary>Answer</summary>
So exactly the reviewed and approved plan runs. If the state changed meanwhile, Terraform rejects the stale plan instead of doing something new.
</details>

3. Why is `cancel-in-progress` set to `false` for the apply workflow?

<details><summary>Answer</summary>
Cancelling a running apply can leave resources half-created and the state locked. Queueing is safe. Plans, which change nothing, may be cancelled.
</details>

4. Which Google service account can a pull-request job become, and which one can it not?

<details><summary>Answer</summary>
It can become the planner (read-only), because that trust rule only checks the repository. It cannot become the applier, because that trust rule requires the job to run in the protected `production` GitHub Environment, which needs a reviewer's approval.
</details>

**Architect**

5. Design the pipeline for 60 stacks owned by 12 teams.

<details><summary>Answer</summary>
A platform-owned reusable workflow, called per stack with inputs (path, environment). Path filters and a matrix limit runs to changed stacks. Per-stack state, per-stack concurrency groups. Planner and applier identities per environment (or per team) with narrow roles. Required reviewers per environment, CODEOWNERS for each stack and for the workflow files. Policy and cost checks in the PR. Drift detection per stack with alerts routed to the owning team and a service-level target. A break-glass process and a pipeline health dashboard.
</details>

6. A team wants auto-revert of drift every night. What do you say?

<details><summary>Answer</summary>
Be careful. Drift may be an emergency fix, or a change by an autoscaler or another controller. Auto-reverting can reintroduce an outage. Start with alert and triage. Auto-revert only for narrow, low-risk resource classes where the code is truly the single source of truth, and exclude fields owned by other systems with `ignore_changes`.
</details>

## 🎤 Interview questions

<details><summary>1. How do you authenticate Terraform in GitHub Actions to GCP without keys?</summary>

Workload Identity Federation. GitHub issues a signed OIDC token for the job. A workload identity pool and provider in GCP trust that issuer with an attribute condition (repository), and a service account allows the federated principal to impersonate it. The job gets short-lived credentials.
</details>

<details><summary>2. Why separate planner and applier identities?</summary>

Plans run on every PR, including code from branches that nobody has reviewed. They need only read access. The applier is powerful and should be reachable only from a protected, approved job.
</details>

<details><summary>3. What is a stale plan?</summary>

A saved plan made against a state that has since changed. Terraform refuses to apply it, which stops unreviewed actions from running.
</details>

<details><summary>4. How do you detect drift?</summary>

A scheduled plan with `-detailed-exitcode` (or `-refresh-only`) against each stack, with read-only credentials, and an alert or issue when the exit code is 2. Then triage: update the code or revert the cloud.
</details>

<details><summary>5. Atlantis versus HCP Terraform?</summary>

Atlantis is a self-hosted PR bot: free, flexible, but you run and secure it. HCP Terraform is hosted: runs, state, policy and drift detection are included, at a price and with platform dependency.
</details>

<details><summary>6. What goes wrong if two applies run at once on one state?</summary>

The backend lock stops the second, so it fails or waits. Without a lock they could overwrite each other's state. In CI use a concurrency group that queues applies, and never force-unlock without checking.
</details>

## 📚 Official docs

- Running Terraform in automation: https://developer.hashicorp.com/terraform/tutorials/automation/automate-terraform
- `terraform plan` (`-out`, `-detailed-exitcode`, `-refresh-only`): https://developer.hashicorp.com/terraform/cli/commands/plan
- `terraform apply` with a saved plan: https://developer.hashicorp.com/terraform/cli/commands/apply
- GitHub Actions OIDC: https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect
- GitHub Actions concurrency: https://docs.github.com/en/actions/using-jobs/using-concurrency
- GitHub deployment environments: https://docs.github.com/en/actions/deployment/targeting-different-environments/managing-environments-for-deployment
- Workload Identity Federation (Google): https://cloud.google.com/iam/docs/workload-identity-federation
- google-github-actions/auth: https://github.com/google-github-actions/auth
- Atlantis: https://www.runatlantis.io/
- HCP Terraform: https://developer.hashicorp.com/terraform/cloud-docs

**Previous:** [17-policy-as-code-and-cost-guardrails](../17-policy-as-code-and-cost-guardrails/Readme.md)  |  **Next:** [19-scaling-terraform-large-codebases](../19-scaling-terraform-large-codebases/Readme.md)
