# Operations, Debugging and Recovery  🏗️

> When an apply fails at 2 a.m., stay calm, read the plan and the logs, check state, and follow a runbook: most Terraform incidents are one of about eight known patterns.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (local lab; `terraform_data` with `local-exec` to simulate failures)

## 🧠 The big idea (real-world analogy)

Think of **an airline pilot with a checklist**.

When an engine light turns on, a good pilot does not guess. They follow a checklist: what do the instruments say, what changed, what is the safest next step. Nobody is a hero. Each failure has a procedure, and the procedure was written after an earlier failure.

| Cockpit | Terraform |
| --- | --- |
| Instruments | The plan, the state, the logs (`TF_LOG`) |
| Checklist for engine failure | Runbook for a failed apply |
| Black box recorder | Versioned state bucket and CI logs |
| Air traffic control | State lock: only one aircraft on the runway |
| Do not fly into a storm to save time | Do not `-lock=false` to save time |
| Post-flight report | Blameless postmortem |

> ⚠️ **Where the analogy breaks:** a plane stops flying when something breaks. A failed Terraform apply **leaves half-built infrastructure running**. Some things are created, some are not, and the state may or may not know about them. The danger is the in-between.

## 🤔 Why does this matter at scale?

Without operational skill, real teams do this:

- Hit **"Error acquiring the state lock"**, panic, and run `force-unlock` while another apply is **still running**. Now two applies corrupt each other.
- See a half-failed apply and run it again from a different laptop with a different version.
- Hit a **429 quota error**, turn parallelism up to "go faster", and make it worse.
- Treat a **tainted** resource as a bug and miss that the next apply will **delete and recreate** it, including a database.
- Never practise recovery. The first time they restore state is in production.

## ⚡ In one minute

- **Read the plan first**: `+` create, `-` destroy, `~` update in place, `-/+` replace. The reason is written next to it.
- **A failed apply is not a rollback.** Everything that finished is kept in state. Fix and run again.
- **Locks protect you.** Find out who holds it before `force-unlock`.
- **Tainted** means "last create failed, will be replaced next apply".
- **429 and eventual consistency** are normal at scale: retry, lower parallelism, add waits, split stacks.
- Turn on logs with `TF_LOG`. Use a **runbook** and practise it.

## 📖 Words you'll see

| Word | Meaning |
| --- | --- |
| **Partial apply** | An apply that stopped midway. Some resources exist, some do not. |
| **Tainted** | State mark: the resource was created but the creation did not finish cleanly. It will be replaced. |
| **State lock** | A marker that says "someone is using this state now". |
| **Force unlock** | Remove the lock by hand. Dangerous if the lock is real. |
| **`TF_LOG`** | Environment variable that turns on detailed logs. |
| **429** | HTTP "too many requests". The cloud API is rate-limiting you. |
| **Eventual consistency** | The cloud says "created" but other services need seconds to see it. |
| **`errored.tfstate`** | A local file Terraform writes if it fails to save state remotely. |
| **Runbook** | A written step-by-step guide for a known incident. |
| **Postmortem** | A blameless write-up after an incident. |

## 🛠️ Before you start

This module assumes you know:

- Plan, apply, destroy and state commands (module 02).
- Remote state and locking (module 03).
- Lifecycle rules (module 07).
- CI pipelines that run Terraform (module 18).

Cost: **free**. The lab uses a local backend, `terraform_data` and `local-exec` to simulate a failing cloud API.

Needs Terraform 1.9 or newer and a Mac or Linux shell (the lab uses `sleep` and `echo`).

## 1. Reading a plan like a professional

Most incidents are visible in the plan **before** you apply. Learn the symbols:

| Symbol | Meaning | Reaction |
| --- | --- | --- |
| `+` | create | Usually fine |
| `~` | update in place | Check what changes |
| `-` | destroy | Stop and ask "why?" |
| `-/+` | destroy and create (replace) | Check the line that says `# forces replacement` |
| `<=` | data source read | Fine |
| `(known after apply)` | Value not known yet | Normal; but may hide a replace downstream |

Read in this order:

1. **The last line**: `Plan: X to add, Y to change, Z to destroy.` Is it the size you expected?
2. **Every `-` and `-/+`**. Find the "forces replacement" argument.
3. **Anything you did not touch.** Unexpected changes mean drift or a provider upgrade.
4. **Sensitive or `(known after apply)` values** that feed other resources.

Other useful views:

```bash
terraform plan -out=tfplan          # save the plan
terraform show tfplan               # read it again
terraform show -json tfplan | jq '.resource_changes[] | {address, actions: .change.actions}'
terraform plan -refresh-only        # show drift only, change nothing
terraform plan -detailed-exitcode   # exit code 0 = no change, 2 = changes, 1 = error
```

`-detailed-exitcode` is the tool that scripts and drift detection use.

## 2. The anatomy of a failed apply

Start with a simple picture. Three resources: A -> B -> C (each depends on the one before).

```text
apply starts
   A  created   ✓  (written to state)
   B  creating  ✗  (cloud returns an error)
   C  never started
apply stops
```

What the state now says:

- A exists, recorded.
- B: either not recorded (the call failed cleanly), or recorded as **tainted** (the call succeeded in part, for example a VM was created but a provisioner failed).
- C: not created.

Key rules:

1. **There is no rollback.** A stays.
2. **Terraform writes state as it goes**, so the next plan sees A as done.
3. Independent branches keep going until they hit an error or finish; then Terraform stops starting new work.
4. **Fix the cause and run apply again.** It continues from where it stopped.

### The dangerous case: the API succeeded but Terraform did not hear

Sometimes the cloud creates the resource, but the network drops before the answer. Terraform does not know. State has nothing; the cloud has the thing. The next apply tries to create it again and fails with "already exists" (HTTP 409).

Fix: **import** it (module 20):

```bash
terraform import google_storage_bucket.assets my-project/my-bucket
```

or use an `import` block and run plan.

### What if the state itself cannot be saved?

If Terraform cannot write the new state to the backend at the end of an apply, it saves a local file `errored.tfstate`. **Do not delete it.** After the backend is back:

```bash
terraform state push errored.tfstate
```

This is a rare, serious case. Make a copy of the file first.

## 3. Tainted resources

A resource is **tainted** when Terraform created it but something failed afterward (typically a provisioner). Terraform then does not trust it and will **replace** it on the next apply.

```text
  # terraform_data.second is tainted, so must be replaced
-/+ resource "terraform_data" "second" { ... }
```

Think before you apply:

- Replacing a stateless item is fine.
- Replacing a database or a disk may **lose data** or change an IP address.

Options:

| Goal | Command |
| --- | --- |
| Accept the replacement | `terraform apply` |
| Force a replacement yourself | `terraform apply -replace="address"` (preferred over the old `taint` command) |
| Keep it as is; it is actually fine | `terraform untaint address` |

The old `terraform taint` command still exists but is discouraged; `-replace` is reviewable in a plan.

## 4. Locks: stuck and real

Error you will meet:

```text
Error: Error acquiring the state lock
Lock Info:
  ID:        1715000000000000
  Path:      gs://my-bucket/prod/default.tflock
  Operation: OperationTypeApply
  Who:       ci-runner@build-17
  Created:   2026-12-10 02:14:07 UTC
```

Read it. It tells you **who** holds the lock and **since when**.

### Decision tree

```text
Lock error
   |
   +-- Is that run still going? (check CI, ask the person)
   |        yes -> WAIT. Do nothing. (Or use -lock-timeout=5m next time.)
   |
   +-- Did the run crash or get cancelled? (runner died, laptop closed)
            yes -> verify nothing else is running, then:
                   terraform force-unlock LOCK_ID
```

### Rules

- **Never** use `-lock=false` as a habit. It removes the one safety that stops two writers.
- Before `force-unlock`: confirm the owner's process is dead. Check CI logs and ask in the team channel.
- After a crash, run `terraform plan` before apply: the state may be partially updated.
- In CI, use a **concurrency group** (module 18) so two runs for one stack never overlap.
- `-lock-timeout=5m` makes a command wait for the lock instead of failing at once.

### How GCS locking works (short)

The GCS backend uses a small lock object next to the state object. Creating it with a "must not exist" condition is atomic, so only one writer wins. If the process dies, the object stays. That is why a stuck lock exists and why `force-unlock` simply deletes that object.

## 5. Logs: `TF_LOG`

Terraform logs are off by default. Turn them on in the shell that runs the command.

```bash
export TF_LOG=DEBUG
export TF_LOG_PATH=./tf.log
terraform plan
```

Levels, from loud to quiet: `TRACE`, `DEBUG`, `INFO`, `WARN`, `ERROR`.

Split Terraform's own logs from the provider's:

```bash
TF_LOG_CORE=WARN TF_LOG_PROVIDER=DEBUG terraform plan
```

What to look for:

- `http.request` and `http.response` lines (provider calls). Find the status code and the **error body** from Google.
- `retrying` messages: retries on 429 and 5xx.
- The **request id** in headers. Support teams ask for it.
- Authentication failures show up as 401 or 403 with a reason.

Safety warning: **debug logs may contain secrets** (tokens in headers, values in bodies). Do not paste raw logs into public tickets. Do not leave `TF_LOG` on in shared CI. If you must, upload as a restricted artifact and delete after.

Other debug tools:

| Tool | Use |
| --- | --- |
| `terraform console` | Try expressions against real state |
| `terraform graph \| dot -Tpng` | See dependency edges (module 01) |
| `terraform state show addr` | See exactly what is stored for one resource |
| `terraform providers` | See provider requirements and versions |
| `terraform validate` | Syntax and type errors without the cloud |
| `gcloud ... describe` | Compare with the real world |

## 6. API limits and eventual consistency

### 429: too many requests

At scale, Terraform sends many calls at once (default parallelism is 10, and a large plan refreshes thousands of resources). Google enforces **per-project, per-minute quotas**.

Symptoms:

```text
Error: googleapi: Error 429: Quota exceeded for quota metric 'Read requests' ...
```

Responses, from best to worst:

1. **Split the stack** so each plan touches fewer resources (module 19).
2. **Lower parallelism**: `terraform apply -parallelism=3`.
3. **Check quotas** in the console and request an increase for what you actually hit.
4. **Run pipelines at different times**, or in different projects.
5. Check the **provider's docs** for settings such as request timeouts and batching.
6. Retries: the Google provider already retries many transient errors. Raising parallelism makes it worse, not better.

### Eventual consistency

Cloud systems are not instant. You create a service account and immediately grant it a role. The grant says "service account does not exist". A second later it would work.

Typical places:

- Service account created, then IAM binding fails with "not found".
- API enabled, then resource creation fails with "API not enabled yet".
- Project created, then billing link, then resources.
- IAM role granted, then the permission does not work for a minute.

What to do:

- Re-run `apply`. Often it just works. Terraform picks up where it left off.
- Use `depends_on` when the dependency is not visible in arguments.
- Add a small delay with the `time_sleep` resource from the `time` provider as a last resort:

  ```hcl
  resource "time_sleep" "wait_for_api" {
    depends_on      = [google_project_service.compute]
    create_duration = "30s"
  }
  ```

- Prefer fixes at the right layer: bootstrap APIs in an earlier stack (module 11) so apps do not race them.

## 7. State recovery

| Situation | Action |
| --- | --- |
| State bucket has versioning, bad write | Restore the previous object generation, then run plan |
| Resource exists but is missing from state | `import` it |
| Resource in state but deleted in the cloud | `terraform plan` shows create; or `state rm` if you want to forget it |
| State file lost, no versions | Rebuild with `import` blocks (module 20); painful, so use versioning |
| State corrupted JSON | `terraform state pull`, repair a copy, `state push` (last resort, with a lock and a second person) |
| `errored.tfstate` exists | Push it back once the backend works |

Before any manual state surgery:

1. **Stop all pipelines** for the stack.
2. **Take a copy**: `terraform state pull > backup-$(date +%Y%m%d-%H%M).json`.
3. Make the smallest change you can.
4. Run `terraform plan`. It should show what you expect and nothing more.
5. Write down what you did.

## 8. Incident runbooks

Keep these in your repo as short markdown files. Four templates:

### Runbook A: apply failed halfway

1. Do not re-run blindly. Read the error.
2. Check the CI run: did it finish, or is it still running? (Lock?)
3. Run `terraform plan` on the same commit.
4. Classify: transient (429, timeout) -> re-run. Permission -> fix IAM. Quota -> request increase. Conflict (409 exists) -> import.
5. Re-run apply. Confirm "no changes" afterward.

### Runbook B: stuck lock

1. Read lock info. Who, when, what operation?
2. Confirm that the owner process is dead.
3. `terraform force-unlock ID`.
4. Plan before apply.

### Runbook C: plan wants to destroy something critical

1. **Do not apply.**
2. Read the plan: find `forces replacement`.
3. Compare code and real values. Did someone edit in the console? A provider upgrade? A renamed address?
4. Fix with `moved`, `ignore_changes`, or revert the code change.
5. Add `prevent_destroy` to the critical resource afterwards.

### Runbook D: suspected state corruption or loss

1. Stop pipelines. Hold the lock.
2. Restore the last good object version from the bucket.
3. Plan, review, re-run.
4. Write a postmortem.

### The blameless postmortem

After the fire: what happened, timeline, root cause, what helped, what hurt, action items with owners. No names for blame, only for ownership. The goal is better runbooks, guardrails and tests.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| Fix forward (re-apply) | Fast; matches how Terraform works | May repeat a bad change | Transient errors, clear cause |
| Restore state and re-plan | Undoes bad state edits | Real world may not match; needs review | State corruption |
| Manual cloud fix, then import | Resolves "already exists" | Manual step outside Git | Partial failure where the thing exists |
| `-lock=false` | Unblocks you | Risk of corruption | Never in shared stacks |
| Higher parallelism | Faster plans (maybe) | More 429 errors | Small stacks with large quotas |
| Lower parallelism | Fewer 429 errors | Slower | Big projects near quota |
| `time_sleep` | Hides consistency races | Hides design issues; slows applies | Truly unobservable propagation delay |

### Failure modes and blast radius

- **Two writers.** Unlock misuse. Result: lost updates in state. Blast radius: that one stack. Prevent with CI concurrency and locks.
- **Half-applied IAM change.** An access path removed but its replacement not yet added: an outage. Prevent with create-before-destroy where it applies and with additive resources (module 14).
- **Mass replace.** One upgrade changes a default and 200 resources are replaced. Prevent with plan gates that flag destroys (module 17).
- **Silent drift.** Console edits. Prevent with scheduled `-refresh-only` plans (module 18).
- **Lost state bucket.** Prevent with versioning, a second location for backups, and tight delete permissions.

### Limits

- Provider and cloud quotas are per project and per minute. Know your top three.
- Locks have no built-in expiry. Plan for stuck locks.
- Logs are large. `TRACE` can fill a disk.

### Security

- Debug logs can include tokens and secret values. Treat as sensitive.
- `force-unlock` and `state push` should need elevated permission and leave an audit trail (bucket access logs, Cloud Audit Logs).
- Restrict who can delete or overwrite the state bucket.

### Cost

- Failed applies can leave billable resources behind (a VM that never joined a group). After a failure, check for orphans.
- Retry storms against APIs can burn quota that other teams need.

### Anti-patterns

- "Just run it again" with no diagnosis.
- `-lock=false` in the pipeline.
- Editing state by hand with no backup.
- No runbooks, only tribal knowledge.
- Debug logs saved forever in the CI cache.
- Auto-applying after a failed plan.

### What big teams do

- Write the first runbook after the first incident, and **test it** in game days.
- Alert on pipeline failures and on locks older than a threshold.
- Version the state bucket, restrict deletes, and replicate or back it up elsewhere.
- Label resources with the stack that owns them, so orphans can be traced.
- Keep a standing "postmortem" folder in the repo.

## 🧪 Hands-on

You will cause a **partial apply**, see a **tainted** resource, recover, and then simulate a **stuck lock**. Free and local. Files are in `lab/`.

1. Prepare:

   ```bash
   cd 21-operations-debugging-and-recovery/lab
   terraform init
   ```

2. Make the second step fail:

   ```bash
   terraform apply -var="fail_second_step=true"
   ```

   Type `yes`.

   ✅ You should see: `terraform_data.first: Creation complete`, then `Error: local-exec provisioner error` with `simulated API error`, and the summary shows 2 added, one resource failed. `third` is not created.

   **What just happened?** `first` finished and is saved. `second` was created but its provisioner failed, so Terraform marked it **tainted**. `third` waited for `second`, so it never started. This is a partial apply.

3. Inspect the state:

   ```bash
   terraform state list
   terraform state show terraform_data.second
   ```

   ✅ You should see `terraform_data.first` and `terraform_data.second` (marked `# (tainted)`).

4. Ask for a plan, with the failure fixed:

   ```bash
   terraform plan
   ```

   ✅ You should see: `terraform_data.second is tainted, so must be replaced` and a `-/+` line, plus `third` as `+`.

   **What just happened?** Terraform does not trust the tainted item and will recreate it. `first` is untouched.

5. Recover by applying without the failure:

   ```bash
   terraform apply
   ```

   ✅ You should see: `Apply complete! Resources: 2 added, 0 changed, 1 destroyed.` (the replacement of `second` plus the new `third`).

6. Read the plan as JSON (a taste of policy checks, module 17):

   ```bash
   terraform plan -out=tfplan
   terraform show -json tfplan | head -c 600
   ```

   ✅ You should see: JSON starting with `"format_version"`. Plan says `No changes`.

7. Turn on logs for one command:

   ```bash
   TF_LOG=DEBUG TF_LOG_PATH=./tf.log terraform plan
   grep -m3 "terraform" tf.log
   ```

   ✅ You should see: many lines. Open `tf.log` and find the `provider` lines. Delete it afterwards (`rm tf.log`).

8. Create a **real lock**. Open two terminals in `lab/`.

   Terminal 1 (holds the lock for 40 seconds, using the replace flag to force work):

   ```bash
   terraform apply -var="sleep_seconds=40" -replace=terraform_data.second
   ```

   Type `yes`. While it runs, go to Terminal 2:

   ```bash
   terraform plan
   ```

   ✅ You should see: `Error: Error acquiring the state lock` with a Lock Info block (ID, Who, Created).

   Now try a patient version:

   ```bash
   terraform plan -lock-timeout=60s
   ```

   ✅ You should see it wait, then succeed when Terminal 1 finishes.

   **What just happened?** The local backend locks like a remote one. The second command was refused (or waited), which is the lock protecting the state. Never `force-unlock` here: the first run was alive.

9. Practice reading `force-unlock` safely. Start the apply in Terminal 1 again, press `Ctrl+C` twice to kill it hard, then in the other terminal run `terraform plan`. If it reports a lock, take the **ID** from the message and use:

   ```bash
   terraform force-unlock LOCK_ID
   ```

   Only because you know the owner process is dead.

## 🧹 Clean up

```bash
terraform destroy
rm -f tfplan tf.log
rm -rf .terraform .terraform.lock.hcl lab.tfstate lab.tfstate.backup
```

If a destroy fails because the lab left a lock, check that no other terminal is running and use the lock steps above.

## ⚠️ Common mistakes

1. **Force-unlocking a live lock.**
2. **`-lock=false`** to save time.
3. **Applying a tainted plan** without noticing it replaces a database.
4. **Re-running with a different Terraform or provider version** than the failed run.
5. **Raising parallelism** when you see 429.
6. **Deleting `errored.tfstate`.**
7. **Posting `TF_LOG` output** with tokens to a public ticket.
8. **Editing state without a backup.**
9. **No runbooks**, so decisions are made under stress.

## ✅ Check yourself

**Q1.** An apply fails after two of three resources were created. Are they rolled back?

<details><summary>Answer</summary>
No. Terraform has no rollback. Finished resources stay in state; fix the cause and apply again to continue.
</details>

**Q2.** What does "tainted" mean, and what happens on the next apply?

<details><summary>Answer</summary>
Creation did not finish cleanly. Terraform will destroy and recreate it. Check what that replacement costs before you apply.
</details>

**Q3.** When is `terraform force-unlock` safe?

<details><summary>Answer</summary>
Only after you have confirmed the process holding the lock is dead (crashed runner, closed laptop) and nobody else is applying.
</details>

**Q4.** You get 429 errors on every plan. Which fix is best?

<details><summary>Answer</summary>
Split the stack into smaller ones and lower parallelism. Increase quotas if needed. Raising parallelism makes it worse.
</details>

**Q5 (architect).** Design the safety net so that a bad state write or lost state does not become a multi-day outage.

<details><summary>Answer</summary>
Versioned bucket with retention, restricted delete rights, replication or scheduled copy to a second location, access logs, runbooks for restore tested in game days, and a way to rebuild by import (code in Git, resource labels to find owners). Separate state per stack to limit blast radius.
</details>

**Q6 (architect).** How do you reduce the number of incidents caused by eventual consistency across 100 stacks?

<details><summary>Answer</summary>
Put slow-propagating things (projects, APIs, service accounts) into earlier layers so later stacks find them ready. Use explicit dependencies. Make pipelines retry on a small set of known transient errors. Avoid blanket sleeps; track which errors recur and fix the design.
</details>

## 🎤 Interview questions

<details><summary>What do you do when apply fails halfway?</summary>
Read the error, check that no run holds the lock, plan on the same commit, classify (transient, permission, quota, conflict), fix, and re-run. There is no rollback; Terraform continues from state.
</details>

<details><summary>How do you debug a provider problem?</summary>
Set `TF_LOG_PROVIDER=DEBUG` with `TF_LOG_PATH`, find the HTTP request and response, compare with `gcloud describe`, and check the provider issue tracker and docs. Remember to scrub secrets.
</details>

<details><summary>A resource is tainted. What next?</summary>
Plan will replace it. If the replacement is unsafe, inspect the real resource; if fine, `untaint`. Prefer `-replace` for deliberate replacements.
</details>

<details><summary>How do you recover a lost or corrupted state?</summary>
Restore from bucket versioning; otherwise rebuild with import blocks. Stop pipelines first and back up what exists.
</details>

<details><summary>What causes "already exists" (409) after a failed apply?</summary>
The cloud created the object but Terraform did not record it. Import it into state.
</details>

<details><summary>How do you handle API rate limits?</summary>
Split stacks, reduce parallelism, request quota increases, stagger pipelines, and rely on provider retries.
</details>

## 📚 Official docs

- [Debugging Terraform](https://developer.hashicorp.com/terraform/internals/debugging)
- [terraform force-unlock](https://developer.hashicorp.com/terraform/cli/commands/force-unlock)
- [Resource tainting and -replace](https://developer.hashicorp.com/terraform/cli/state/taint)
- [GCS backend](https://developer.hashicorp.com/terraform/language/backend/gcs)
- [terraform plan options (-detailed-exitcode, -refresh-only)](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [Google provider guides and quotas](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
- [Time provider: time_sleep](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/sleep)

**Previous:** [20-refactoring-and-upgrading-safely](../20-refactoring-and-upgrading-safely/Readme.md)  |  **Next:** [22-best-practices-and-architecture-patterns](../22-best-practices-and-architecture-patterns/Readme.md)
