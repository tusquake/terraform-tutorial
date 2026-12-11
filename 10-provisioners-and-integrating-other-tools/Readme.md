# 10 - Provisioners and Integrating Other Tools  🏗️

> Know why provisioners are the last resort, use `terraform_data` and the `external` data source safely, and hand work off cleanly to Ansible, Helm and kubectl.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~50 min | **Cost:** free (local only)

---

## 🧠 The big idea (real-world analogy)

Terraform is a **builder** who follows a blueprint. The blueprint lists walls, doors and windows, and the builder can compare the house to the blueprint at any time and say "this window is missing".

A **provisioner** is like handing the builder a sticky note: "after you finish the kitchen, also go and shake hands with the neighbour". The builder does it, but he **cannot check later** that the handshake happened, cannot undo it, and does not know what it was for. If the neighbour is not home, the builder is stuck.

| Building site | Terraform |
|---|---|
| Blueprint item | A resource (declarative, can be compared and repaired) |
| Sticky-note chore | A provisioner (an action, not tracked) |
| The builder's own tools | Built-in resources and providers |
| Calling the electrician | Handing off to Ansible, Helm, kubectl |
| The finished-job card the electrician reads | **Outputs** (a stable contract) |

**Where it breaks:** a human builder remembers. Terraform runs a provisioner **once**, at create (or destroy). If you edit the command afterwards, nothing happens because the resource already exists.

---

## 🤔 Why does this matter at scale?

- A `remote-exec` that installs software over SSH works on Monday. On Tuesday the VM is replaced and the script runs against a half-booted machine and fails. Applies become flaky.
- A resource is **tainted** by a failed provisioner. The next plan wants to destroy and recreate a production VM, because a script exited with code 1.
- Ten teams each embed a different `local-exec` calling `gcloud`. Nobody can tell which commands run in which stack.
- Terraform is used to deploy application releases (Helm charts, DB migrations). Every release becomes an infrastructure change request, and infrastructure plans get slow.
- A stack's outputs change names and silently break three downstream pipelines.

---

## ⚡ In one minute

- Provisioners are **imperative** commands inside a **declarative** tool. HashiCorp calls them a last resort.
- A provisioner runs only at **create** or **destroy** time. It is not part of drift detection.
- A failed one **taints** the resource by default.
- Prefer, in order: (1) a real resource or provider, (2) `user_data`/startup scripts/images, (3) a config tool like Ansible, (4) `terraform_data` + `local-exec` as a bridge.
- `terraform_data` replaces `null_resource`. No extra provider needed.
- `data "external"` calls a program at **plan** time. Keep it fast, deterministic, side-effect free.
- **Outputs are an API.** Version them, keep them stable, never put secrets in them.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Provisioner** | A command Terraform runs on create or destroy of a resource. |
| **local-exec** | Runs a command on the machine running Terraform. |
| **remote-exec** | Runs commands on a remote machine over SSH or WinRM. |
| **file provisioner** | Copies a file to a remote machine. |
| **terraform_data** | A built-in resource with no real-world effect. A safe anchor for logic and provisioners. |
| **triggers_replace** | A `terraform_data` argument. When it changes, the resource is replaced. |
| **Tainted** | Marked as "needs rebuilding" because creation partly failed. |
| **external data source** | A data source that runs a program and reads its JSON output. |
| **Idempotent** | Running twice has the same effect as running once. |
| **Hand-off** | Terraform finishes its part and passes values to another tool. |

---

## 🛠️ Before you start

**Assumed you can already:** write resources and outputs, use `depends_on`, understand tainting at a basic level, and read a plan.

**You need:** Terraform 1.9+, a POSIX shell (`sh`). Providers used: `local`, `external`. No account, no cost.

**Files:** `main.tf` (five examples), `scripts/host-info.sh` (the external program), `variables.tf`, `outputs.tf`, `versions.tf`.

---

## 1. Why provisioners are a last resort

### 1.1 What Terraform can and cannot do with them

| Terraform normally... | With a provisioner... |
|---|---|
| Knows the desired state | Knows only "run this command" |
| Shows exactly what will change in the plan | Plan shows nothing about what the command will do |
| Detects drift and repairs it | Cannot detect that the command's effect was undone |
| Can destroy what it created | Cannot undo what the command did (unless you write a destroy provisioner, which is fragile) |
| Is repeatable | Depends on network, tools installed on the runner, shell dialect |

### 1.2 When they run

A provisioner is attached to a **resource** and runs:

- **After create** (the default).
- **Before destroy** (`when = destroy`).

It does **not** run on in-place updates. If the resource is not replaced, editing the command changes nothing. That surprises everyone once.

### 1.3 Failure behaviour

| `on_failure` | Result |
|---|---|
| `fail` (default) | The apply stops with an error. The resource is saved in state as **tainted**. The next plan wants to replace it. |
| `continue` | The error is ignored, the apply continues. |

For **destroy-time** provisioners, a failure leaves the resource in state and blocks the destroy. That is how a broken cleanup script can make a destroy impossible. A `when = destroy` provisioner can only refer to `self`, not other resources, because those may already be gone.

---

## 2. `terraform_data`: the modern anchor

Older code uses `null_resource` from the `null` provider. Since Terraform 1.4, the built-in `terraform_data` does the same without downloading a provider.

```hcl
resource "terraform_data" "say_hello" {
  input            = var.message
  triggers_replace = [var.message]

  provisioner "local-exec" {
    command = "echo \"Created: $MSG\" >> ${path.module}/out/provisioner.log"
    environment = {
      MSG = self.input
    }
  }
}
```

Line by line:

- `input` stores a value. After apply it is readable as `.output`. This makes `terraform_data` handy as a general "value holder" in the graph.
- `triggers_replace` is a list. When any item changes, the resource is **replaced**, and the provisioner runs again.
- `environment` passes data to the command as environment variables.

### 2.1 Always pass data through `environment`, not string splicing

```hcl
# RISKY: if self.input contains a quote or `; rm -rf`, the shell obeys it
command = "echo Created: ${self.input}"

# SAFER: the value stays data, the shell never parses it
command = "echo \"Created: $MSG\""
environment = { MSG = self.input }
```

This avoids quoting bugs and shell injection when values come from variables.

### 2.2 `interpreter`

By default `local-exec` uses `/bin/sh -c` on Unix. You can choose one:

```hcl
provisioner "local-exec" {
  interpreter = ["/bin/bash", "-c"]
  command     = "set -euo pipefail; some-command"
}
```

Use `set -euo pipefail` so a failure in the middle of a script is not hidden by a later successful line.

### 2.3 Anti-pattern: "run on every apply"

```hcl
triggers_replace = [timestamp()]
```

This makes the resource replaced on **every** plan, so your pipeline always shows changes and teams stop trusting plans. If you need a job on every deploy, run it as a pipeline step, not inside Terraform.

---

## 3. `remote-exec` and `file`: avoid

`remote-exec` needs a `connection` block (SSH keys, host reachable, firewall open). Problems:

- The VM may not accept SSH yet. You add retries and sleeps.
- Private keys must be available to the Terraform runner (see module 09).
- Failures taint the VM.
- It cannot rerun without replacing the VM.

Better options on GCP:

| Need | Use instead |
|---|---|
| Install software at first boot | A startup script, or better, a prebuilt **image** (Packer) |
| Configure after boot, repeatably | Ansible or OS Config in a separate step |
| Run a one-off on a container platform | Cloud Run job, Cloud Build step |
| Seed a database | A migration tool in the app pipeline |

Rule: **if you want it to be repeatable and checkable, it must be a resource or an external tool with its own state.**

---

## 4. The `external` data source

Sometimes you need a fact that no provider offers, for example "the latest approved image tag from our internal API".

```hcl
data "external" "host_info" {
  program = ["sh", "${path.module}/scripts/host-info.sh"]

  query = {
    label = var.message
  }
}
```

The contract:

| Direction | Rule |
|---|---|
| stdin | A JSON object made from `query` |
| stdout | **One flat JSON object**, and every value must be a **string** |
| exit code | `0` for success. Non-zero fails the plan, with stderr as the message |

You read results with `data.external.host_info.result.kernel`.

Pitfalls to know:

1. It runs on **every plan and refresh**. Keep it fast.
2. It must have **no side effects**. A data source can run many times.
3. Output must be **deterministic** for the same input, or you get perpetual diffs.
4. The tools it needs (`jq`, `curl`) must exist on every runner, laptops and CI.
5. Lists and maps must be JSON-encoded into a string and decoded with `jsondecode()`.
6. Secrets in `query` are stored in state (data source arguments are saved).

Alternatives first: is there a provider data source, a `http` data source, or a published output you could read instead?

---

## 5. Hand-off patterns: Terraform builds, others configure

The healthy mental model: **Terraform owns infrastructure lifecycle. Other tools own what runs on it.**

```mermaid
graph LR
  TF[Terraform stack] -->|outputs / generated file| AN[Ansible]
  TF -->|outputs| HE[Helm / kubectl]
  TF -->|kubernetes provider| K8[Cluster objects]
  TF -->|outputs| CI[CI pipeline]
```

### 5.1 Pattern A: outputs as an API

```hcl
output "inventory" {
  description = "Contract for downstream tools. schema_version changes on breaking changes."
  value = {
    schema_version = 1
    hosts = { web-1 = "10.0.0.11", web-2 = "10.0.0.12" }
  }
}
```

Another tool reads it:

```bash
terraform output -json inventory | jq -r '.hosts | to_entries[] | "\(.key) \(.value)"'
```

Treat output names and shapes like a **public API**:

- Add `description` for every output.
- Never remove or rename without a deprecation period (keep the old one for a while).
- Add a `schema_version` when consumers parse structure.
- **No secrets** in outputs (module 09).
- Prefer a few well-shaped objects over fifty loose values.

### 5.2 Pattern B: generated files

```hcl
resource "local_file" "inventory" {
  filename = "${path.module}/out/inventory.json"
  content  = jsonencode({ schema_version = 1, hosts = { /* ... */ } })
}
```

Terraform tracks the file (it is a real resource), so a change updates it. Good for Ansible inventories or config for a script. In CI, publish it as an artifact; do not rely on a path on someone's laptop.

### 5.3 Pattern C: the Kubernetes and Helm providers

The `kubernetes` and `helm` providers let Terraform create namespaces, Helm releases and similar objects. This is right for **platform add-ons** that change rarely (ingress controller, cert-manager). It is wrong for **application releases** that change daily. Also, **do not create the cluster and its in-cluster objects in the same stack**: the provider needs the cluster's endpoint and credentials, which do not exist when the first plan is made. Split into two stacks. Module 15 expands on this.

### 5.4 Pattern D: Ansible or a script as a pipeline step

Run Terraform, export outputs, run Ansible in the next stage. Each tool does its job, each has its own logs and retries. A failed Ansible run does **not** taint your VM.

### 5.5 Pattern E: GitOps for apps

Terraform makes the cluster and installs Argo CD or Flux. After that, Git is the source of truth for application manifests, and Terraform stays out of the release path.

### 5.6 Which one to use?

| You need... | Use |
|---|---|
| A cloud object | The provider's resource |
| First-boot setup of a VM | Startup script / custom image |
| Ongoing OS configuration | Ansible / OS Config |
| Cluster add-ons that rarely change | Helm provider in a **separate** stack |
| App releases | GitOps or the app pipeline |
| A lookup no provider has | `external` data source (or an internal API behind `http`) |
| One-off glue between steps | `terraform_data` + `local-exec`, documented |

---

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Provisioner (`local-exec`) | Quick glue, no extra tool | Not tracked, not repairable, taints on failure | A one-off bridge you can explain in one line |
| `remote-exec` | Works on any SSH box | Needs network and keys, flaky, taints | Almost never |
| Startup script | Runs from the cloud side, no SSH | Hard to debug, runs each boot | Tiny bootstrap |
| Custom image (Packer) | Fast, repeatable, immutable | Build pipeline needed | Production fleets |
| Ansible after Terraform | Rich, idempotent, own logs | Another tool and inventory | Config of long-lived hosts |
| Helm/Kubernetes provider | One tool, one plan | Provider and cluster ordering problems, slow plans | Stable add-ons in a separate stack |
| `external` data source | Fills gaps quickly | Hidden runtime deps, runs every plan | When no provider exists and the script is tiny |
| GitOps | Apps deploy without Terraform | Another system to run | Many apps, frequent releases |

### Failure modes and blast radius

- **Tainted production resource** after a flaky script: next apply recreates it. Mitigate with `on_failure = continue` only where truly safe, or keep scripts out of Terraform.
- **Broken destroy** because a destroy-time provisioner fails. The stack cannot be torn down until fixed. Keep destroy provisioners trivial.
- **`external` with a network call** makes every plan slow and flaky, and plans on a laptop differ from CI.
- **Output contract break** stops downstream pipelines. Blast radius is every consumer.
- **Secret in `query` or output** lands in state or logs.

### Limits

- Provisioners do not run on in-place updates.
- Destroy-time provisioners can only reference `self` (and variables/`path`), not other resources.
- `external` results are strings only.
- Provisioners may be disabled or discouraged in some platforms (for example, some managed runners restrict them). Check your platform.

### Security

- Provisioners execute arbitrary commands on the runner. In CI, that is the runner's identity. Review any PR that adds one, as you would review a deployment script.
- `external` programs are also code execution at plan time, **even on pull requests from forks**. Do not run plans for untrusted PRs on privileged runners.
- Never log command arguments that contain secrets.

### Cost

Mostly hidden cost: debugging time, flaky pipelines. Nothing runs in the cloud, so no cloud bill.

### Anti-patterns

- `timestamp()` triggers.
- `remote-exec` to install packages.
- Using Terraform as a deployment tool for application releases.
- Parsing `terraform output` text instead of `-json`.
- Output names that change with each refactor.

### What big teams do

They ban `remote-exec` by policy (a check in CI, module 17), allow `local-exec` only with a code-owner approval and a comment naming the reason, publish stack outputs as a **documented contract** (sometimes into a config store), and keep Terraform out of the application release path.

---

## 🧪 Hands-on

Free and local.

### Step 1: init and plan

```bash
cd 10-provisioners-and-integrating-other-tools
terraform init
terraform plan
```

✅ You see 4 resources to add and an output `host_kernel` from the external data source (the value is known at plan time, for example `Darwin` or `Linux`).

**What just happened?** The data source ran the script during **plan**, before any resource was created.

### Step 2: apply and read the log

```bash
terraform apply
cat out/provisioner.log
cat out/inventory.json
```

✅ The log has `Created: first run`. The `best_effort` resource failed on purpose and was ignored. The inventory JSON has `schema_version`.

### Step 3: edit the command: nothing happens

Change the text in the first provisioner's `command` in `main.tf` (for example `Created` to `Made`) and run:

```bash
terraform plan
```

✅ You should see **No changes**. The provisioner is not part of the comparison. Revert the edit.

### Step 4: trigger a re-run properly

```bash
terraform apply -var message="second run"
cat out/provisioner.log
```

✅ `terraform_data.say_hello` is **replaced** and the log gets `Created: second run`. The destroy-time provisioner printed `Destroying now` for the old object.

### Step 5: see tainting

Change the `best_effort` provisioner to `on_failure = fail` (or delete that line) and run:

```bash
terraform apply
terraform plan
```

✅ The apply fails with the `ls` error. The next plan says `terraform_data.best_effort is tainted, so must be replaced`. Revert the change.

### Step 6: consume the output as an API

```bash
terraform output -json inventory
```

✅ You see structured JSON. That is what Ansible or a script would read.

---

## 🧹 Clean up

```bash
terraform destroy
rm -rf out .terraform .terraform.lock.hcl terraform.tfstate*
```

---

## ⚠️ Common mistakes

| Mistake | Fix |
|---|---|
| Expecting an edited provisioner to re-run | Change `triggers_replace` or use `-replace` |
| Splicing variables into command text | Use `environment` |
| `timestamp()` in triggers | Run recurring jobs in the pipeline |
| External script prints nested JSON or numbers | Flat object, string values only |
| Using `remote-exec` for installs | Image or Ansible |
| Cluster + Helm releases in one stack | Two stacks |
| Parsing human-readable output | Use `terraform output -json` |
| Putting secrets in outputs | Keep them out; see module 09 |

---

## ✅ Check yourself

**1. When does a provisioner run, and when does it not?**
<details><summary>Answer</summary>
On create (default) or before destroy (`when = destroy`). Not on in-place updates, and not as part of drift detection.
</details>

**2. What happens when a create-time provisioner fails?**
<details><summary>Answer</summary>
By default the apply fails and the resource is marked tainted, so the next plan recreates it. With `on_failure = continue` the error is ignored.
</details>

**3. Why prefer `terraform_data` over `null_resource`?**
<details><summary>Answer</summary>
It is built in (no extra provider), supports `input`/`output` and `triggers_replace`, and is the recommended replacement.
</details>

**4. What are the rules for the external data source's output?**
<details><summary>Answer</summary>
One flat JSON object on stdout, string values only, exit code 0.
</details>

**5. (Architect) A team wants Terraform to deploy app releases with Helm. What do you advise?**
<details><summary>Answer</summary>
Keep Terraform for the cluster and slow-changing add-ons in a separate stack. Use GitOps or the app pipeline for releases, so releases do not need infrastructure plans, and so cluster and workload lifecycles are independent.
</details>

**6. (Architect) How do you make stack outputs a safe contract?**
<details><summary>Answer</summary>
Document each output, add a `schema_version` object, avoid renames (deprecate first), no secrets, consider publishing to a config store or reading through data sources, and add contract tests in CI.
</details>

---

## 🎤 Interview questions

<details><summary>1. Why does HashiCorp call provisioners a last resort?</summary>
They are imperative, not tracked in state, not visible in plans, not repairable, and failures taint resources.
</details>

<details><summary>2. null_resource vs terraform_data?</summary>
`terraform_data` is the built-in replacement (since 1.4) with `triggers_replace` and `input`/`output`, no provider download.
</details>

<details><summary>3. How would you configure a VM after creating it?</summary>
Custom image or startup script for the baseline; Ansible or OS Config for ongoing configuration, run as a separate step.
</details>

<details><summary>4. What are the risks of the external data source?</summary>
Runs on every plan, hidden dependencies on tools, must be deterministic and side-effect free, and is code execution during plan.
</details>

<details><summary>5. How should Terraform hand values to another tool?</summary>
Through stable, documented outputs read with `terraform output -json`, or generated files tracked as resources.
</details>

<details><summary>6. Why not create a GKE cluster and Helm releases in one apply?</summary>
The Kubernetes/Helm providers need the cluster endpoint at configuration time, which does not exist on the first run, and the lifecycles differ.
</details>

---

## 📚 Official docs

- [Provisioners](https://developer.hashicorp.com/terraform/language/resources/provisioners/syntax)
- [terraform_data](https://developer.hashicorp.com/terraform/language/resources/terraform-data)
- [external data source](https://registry.terraform.io/providers/hashicorp/external/latest/docs/data-sources/external)
- [Output values](https://developer.hashicorp.com/terraform/language/values/outputs)
- [Kubernetes provider](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs)
- [Helm provider](https://registry.terraform.io/providers/hashicorp/helm/latest/docs)

---

**Previous:** [09 - Secrets, ephemeral values and state security](../09-secrets-ephemeral-values-and-state-security/Readme.md)  |  **Next:** [11 - GCP landing zone with Terraform](../11-gcp-landing-zone-with-terraform/Readme.md)
