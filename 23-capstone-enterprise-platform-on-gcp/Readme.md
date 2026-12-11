# Capstone: An Enterprise Platform on GCP  🏗️

> Bring the whole track together: bootstrap remote state, build a private network and a web tier, guard the plan with policy, and run it through a plan-on-PR, apply-on-merge pipeline.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~90 min | **Cost:** small (2 x e2-micro VMs, Cloud NAT, a few buckets; a few cents per hour. **Destroy at the end**)

## 🧠 The big idea (real-world analogy)

Think of **opening a new branch of a bank**.

Before the first customer walks in, a lot happens in a fixed order: the land is bought and the vault bolted down (bootstrap), the building and the doors are built (network), the counters and staff are set up (compute), the safety inspector checks the plans (policy), and the head office approves every change (pipeline). Nobody skips straight to "open the doors".

| Bank branch | This capstone |
| --- | --- |
| Land, vault and keys | `bootstrap/`: APIs, state bucket, runner service account |
| Building and doors | `platform/modules/network`: VPC, subnet, firewall, NAT |
| Counters and staff | `platform/modules/compute`: instance template and managed group |
| Safe-deposit boxes | `platform/modules/storage`: versioned bucket |
| Safety inspector | `policy/guardrails.rego` run on the plan |
| Head office sign-off | `pipeline/terraform.yml`: plan on PR, apply on merge |

> ⚠️ **Where the analogy breaks:** a bank has one head office. Real platforms have many teams and many branches (projects, environments). This capstone builds **one** slice end to end. The design choices you make here (layers, contracts, guardrails) are what let you repeat it a hundred times.

## 🤔 Why does this matter at scale?

Each earlier module fixed one problem. Together they answer: "how do I run Terraform for a company?". Without the whole picture:

- Teams have great modules but no bootstrap story. The first state bucket is clicked by hand and nobody knows how.
- A pipeline exists but has no policy. A public firewall rule gets merged.
- Everything works in dev, but nobody knows the **order** to build and destroy it in.
- The capstone project is built once and then rots, because there are no checks.

## ⚡ In one minute

- **Order**: bootstrap -> platform -> (later) apps. Destroy in the reverse order.
- **Bootstrap** uses local state. Everything after it uses the **GCS remote backend**.
- **No public IPs** on VMs: outbound goes through Cloud NAT; admin access goes through IAP.
- **Policy** reads the plan JSON and blocks open firewalls, bucket mistakes and unexpected deletes.
- **Pipeline** shows the plan on PRs, applies from `main`, one run at a time, using short-lived credentials.
- It costs a little. **Destroy when done.**

## 📖 Words you'll see

| Word | Meaning |
| --- | --- |
| **Bootstrap** | The first, hand-started step that creates what everything else needs. |
| **Partial backend config** | `backend "gcs" {}` with values passed at `init` time. |
| **Cloud NAT** | Lets VMs without public IP reach the internet outbound only. |
| **IAP** | Identity-Aware Proxy: Google's front door for admin access to private VMs. |
| **MIG** | Managed instance group: a set of identical VMs managed as one. |
| **Plan JSON** | `terraform show -json tfplan`. Machine-readable plan. |
| **Conftest** | A tool that runs OPA (Rego) policies on files such as plan JSON. |
| **WIF** | Workload Identity Federation (module 18): CI logs in without key files. |

## 🛠️ Before you start

This module assumes you completed modules 11 to 18 or know:

- The landing zone ideas: projects, APIs, service accounts (11).
- Networking basics: custom VPC, firewall, NAT (12).
- MIGs and templates (13).
- IAM additive vs authoritative (14).
- Remote state and locking (03).
- Policy as code (17) and CI/CD (18).

What you need:

- A **sandbox GCP project** with billing enabled, and rights to enable APIs, create buckets, networks, service accounts and VMs. Use a throwaway project.
- `gcloud` installed and logged in (`gcloud auth application-default login`).
- Terraform 1.9 or newer.
- Optional: `conftest` (for the policy step).

**Cost:** two `e2-micro` VMs, one Cloud NAT gateway (small hourly charge plus data) and a few small buckets. It is typically a few cents per hour. Forgetting it for a month costs real money. **Destroy at the end.**

> This capstone does not create a GCP organisation, folders or billing accounts. Those need org-level rights (module 11). The design here fits inside one project so you can try it safely.

## 1. The architecture

```text
                      you / CI runner
                            |
             +--------------+---------------+
             |                              |
      bootstrap/ (local state)       platform/ (GCS state)
             |                              |
   +---------+----------+         +---------+----------------------+
   | APIs enabled       |         | VPC + subnet                    |
   | state bucket       |         |   firewall: IAP, health checks  |
   | runner SA          |         |   Cloud Router + NAT            |
   +--------------------+         | MIG (2 VMs, no public IP)       |
                                  | bucket (versioned, private)     |
                                  +---------------------------------+

 policy/guardrails.rego  --> checks plan JSON in CI
 pipeline/terraform.yml  --> GitHub Actions: plan on PR, apply on merge
```

Folder map:

```text
23-capstone-enterprise-platform-on-gcp/
  bootstrap/            versions.tf, variables.tf, main.tf, outputs.tf
  platform/             versions.tf (gcs backend), variables.tf, main.tf, outputs.tf
    modules/network/    VPC, subnet, firewalls, router, NAT
    modules/compute/    service account, template, health check, MIG
    modules/storage/    versioned private bucket
  policy/               guardrails.rego
  pipeline/             terraform.yml
```

### Which earlier modules are used where

| Piece | Idea from |
| --- | --- |
| Bootstrap order, APIs, runner SA | 11 landing zone |
| VPC, NAT, IAP, firewall design | 12 networking |
| Template, MIG, health check, `create_before_destroy` | 13 compute |
| Additive bucket IAM, uniform access, versioning | 14 IAM and storage |
| Layer split and contracts | 19 scaling, 22 patterns |
| `check` block, validation | 07 lifecycle |
| Backend with locking | 03 remote state |
| Plan JSON and Rego | 17 policy |
| Pipeline and concurrency | 18 CI/CD |
| Tests (add your own) | 16 testing |

## 2. Bootstrap: the chicken-and-egg step

Remote state needs a bucket. The bucket needs Terraform. Break the circle with a small stack that uses **local state**.

```hcl
resource "google_storage_bucket" "state" {
  name                        = "${var.project_id}-tfstate-${random_id.suffix.hex}"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # sandbox only

  versioning {
    enabled = true
  }
}
```

Line by line:

- Name includes the project and a suffix, because bucket names are global.
- `uniform_bucket_level_access` means IAM only (no object ACLs).
- `public_access_prevention = "enforced"` blocks any public sharing.
- **Versioning** keeps older copies of the state so a bad write can be undone (module 21).
- `force_destroy = true` is for the sandbox. In real life, set it to `false`.

It also enables APIs with `for_each`, and creates a service account for the runner with an **additive** grant on this one bucket (`google_storage_bucket_iam_member`), so it cannot remove anyone else's access.

In real life, you would also:

- Put the state bucket in its own **admin project**.
- Add a retention policy and a replication copy.
- Grant WIF access to the runner (module 18).

## 3. Platform: private by default

### Network

```hcl
resource "google_compute_router_nat" "main" {
  name                               = "${var.name_prefix}-nat"
  router                             = google_compute_router.main.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}
```

- The router and NAT let VMs **without public IPs** download packages.
- Nothing from the internet can start a connection to the VMs.
- `private_ip_google_access = true` on the subnet lets VMs reach Google APIs privately.

Firewall rules are narrow and target a network tag:

| Rule | Source | Port | Purpose |
| --- | --- | --- | --- |
| allow-http | your `web_cidr` | 80 | Reserved for a future load balancer or VPN |
| allow-health-check | Google ranges `35.191.0.0/16`, `130.211.0.0/22` | 80 | MIG health checks |
| allow-iap-ssh | `35.235.240.0/20` | 22, 80 | Admin via IAP and a test tunnel |

### Compute

Key lines:

```hcl
shielded_instance_config {
  enable_secure_boot          = true
  enable_vtpm                 = true
  enable_integrity_monitoring = true
}

metadata = {
  enable-oslogin = "TRUE"
}
```

- Shielded VM settings protect against boot-level tampering.
- OS Login ties SSH access to IAM instead of copied keys.
- `lifecycle { create_before_destroy = true }` on the template with `name_prefix` means a changed template is created before the old one is removed, so the MIG can switch safely (module 13).

### Storage

A private bucket, versioned, with `uniform_bucket_level_access` and `public_access_prevention`. The VMs read it using an additive IAM member in the root, because it connects two modules.

### Guardrail in code: `check`

```hcl
check "web_range_not_world" {
  assert {
    condition     = var.web_cidr != "0.0.0.0/0"
    error_message = "web_cidr is open to the whole internet. Use your own /32."
  }
}
```

A `check` block produces a **warning** and never stops the apply, so it is a good place for soft guardrails. Hard rules go into variable validation (already there) or into policy.

## 4. Policy: the inspector

`policy/guardrails.rego` reads the plan JSON. Three rules:

1. No firewall with `0.0.0.0/0` as a source.
2. Every bucket must have uniform bucket-level access.
3. No resource that is deleted and not recreated.

Run it locally:

```bash
terraform plan -out=tfplan -var="project_id=..." -var="web_cidr=..."
terraform show -json tfplan > plan.json
conftest test plan.json --policy ../policy
```

In CI the same two commands run, so the check on your laptop and the check on the PR are identical. For policy design, trade-offs and Sentinel, see module 17.

## 5. Pipeline: plan on PR, apply on merge

Open `pipeline/terraform.yml`. The important ideas:

| Idea | Where in the file |
| --- | --- |
| No stored keys: WIF token | `id-token: write` and `google-github-actions/auth` |
| Plan only on pull requests | `if: github.event_name == 'pull_request'` |
| Apply only on `main` | `push` trigger plus `environment: production` for a human gate |
| One run at a time | `concurrency` group, `cancel-in-progress: false` |
| Policy before merge | conftest step reads `plan.json` |
| Reviewers see the plan | The plan file is uploaded as an artifact (add a comment step if you like) |
| Same Terraform version everywhere | `terraform_version` pinned |

Things to improve in a real setup:

- Apply the **saved plan file** from the PR (not a fresh plan), so what was reviewed is what runs (module 18).
- Add a scheduled drift job (`terraform plan -detailed-exitcode`).
- Use a separate pipeline and service account for `bootstrap/`, with manual approval.
- Pin action versions by commit SHA for supply-chain safety.

Everything in the pipeline file is text for you to copy into a repository. It is not run by this tutorial.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
| --- | --- | --- | --- |
| Bootstrap by Terraform (local state, then migrate) | Reproducible; documented | One manual first run | Always, for a new org |
| Bootstrap by script or console | Fast first time | Not repeatable; no review | Never beyond a lab |
| No public IP + NAT + IAP | Small attack surface | NAT cost; slightly more setup | Default for private workloads |
| Public IPs with tight firewall | Simple | Larger surface; IP exhaustion | Short experiments |
| Plan on PR, apply on merge | Reviewed and auditable | Merge queue and slow feedback | Most teams |
| Apply from laptop | Fast | No audit; version drift | Sandbox only |
| Policy in CI only | Easy | Console changes bypass it | Start here, add org policies later (module 14) |
| Policy in CI plus org policies | Defence in depth | More to manage | Regulated or large orgs |

### Failure modes and blast radius

- **Bootstrap state lost.** The bootstrap stack manages the bucket that holds other state. Keep its state in a second, backed-up place (or migrate it into the bucket with a separate prefix) and protect the bucket from deletion.
- **Runner too powerful.** If the pipeline SA is project owner, a bad PR can do anything. Scope roles per stack.
- **Public IP added later.** Policy and org policy `constraints/compute.vmExternalIpAccess` stop that.
- **NAT port exhaustion.** Many VMs through one NAT can run out of ports. Watch NAT metrics and add addresses if needed.
- **Template change causes a mass replacement.** `create_before_destroy` plus rolling update settings limit impact (module 13).
- **Apply of a stale plan.** Use saved plans and lock.

### Limits

- Bucket names are global; project-prefixed names help.
- Service account ids are 6 to 30 characters, so names are cut with `substr`.
- NAT and router are regional.
- IAP TCP forwarding needs the IAP firewall range and IAM rights for the user (check the IAP docs for the exact role).
- API enablement can take seconds to propagate (module 21).

### Security

- No service account keys anywhere; WIF in CI.
- Private VMs, shielded VM, OS Login.
- State bucket private, versioned, access limited to the runner and a small admin group.
- Policy blocks wide-open rules before merge.
- Secrets never go through Terraform variables (module 09).

### Cost

- Biggest recurring items here: the VMs and Cloud NAT. Both are small.
- Use `e2-micro`, 1 to 2 instances, and destroy after use.
- Real estates add budgets and Infracost (module 17).

### Anti-patterns

- Applying the platform before bootstrap exists and using a local state "just for now".
- A shared admin key.
- Skipping policy because "we trust our reviewers".
- Destroying bootstrap first (you lose the state of everything else).

### What big teams do

- Bootstrap lives in a private "seed" project owned by a very small group.
- Each layer and environment has its own state prefix and service account.
- Pipelines are generated from one template.
- A change that touches bootstrap needs two approvers and a runbook.
- Game days: delete a state, restore it, practise (module 21).

## 🧪 Hands-on

Set a few shell variables first. Use your **sandbox** project.

```bash
export PROJECT_ID="your-sandbox-project"
export MY_IP="$(curl -s https://checkip.amazonaws.com)/32"
cd 23-capstone-enterprise-platform-on-gcp
```

### Part A: bootstrap

1. Create the state bucket and runner:

   ```bash
   cd bootstrap
   terraform init
   terraform plan -var="project_id=$PROJECT_ID"
   terraform apply -var="project_id=$PROJECT_ID"
   ```

   Type `yes`.

   ✅ You should see: about 8 resources added (4 APIs, random id, bucket, service account, IAM member) and outputs `state_bucket` and `runner_service_account`.

   **What just happened?** Terraform enabled APIs and created a versioned private bucket, using **local** state in `bootstrap/terraform.tfstate` (keep it safe for now).

2. Save the bucket name:

   ```bash
   export STATE_BUCKET="$(terraform output -raw state_bucket)"
   echo "$STATE_BUCKET"
   ```

### Part B: platform with remote state

3. Initialise with the GCS backend:

   ```bash
   cd ../platform
   terraform init -backend-config="bucket=$STATE_BUCKET" -backend-config="prefix=capstone/platform"
   ```

   ✅ You should see: `Successfully configured the backend "gcs"!`

   **What just happened?** The backend block was empty on purpose. Bucket and prefix are passed in at init, so the same code can be used in different environments.

4. Plan and save:

   ```bash
   terraform plan -out=tfplan -var="project_id=$PROJECT_ID" -var="web_cidr=$MY_IP"
   ```

   ✅ You should see: about 14 to add: network, subnet, 3 firewalls, router, NAT, service account, template, health check, MIG, bucket, object, IAM member, random id.

### Part C: policy

5. Check the plan against the Rego rules (skip if you did not install conftest):

   ```bash
   terraform show -json tfplan > plan.json
   conftest test plan.json --policy ../policy
   ```

   ✅ You should see: `N tests, N passed`.

6. Prove the policy bites. Plan with an open range:

   ```bash
   terraform plan -out=bad.tfplan -var="project_id=$PROJECT_ID" -var="web_cidr=0.0.0.0/0"
   terraform show -json bad.tfplan > bad.json
   conftest test bad.json --policy ../policy
   ```

   ✅ You should see: a `FAIL` line naming the firewall `allows 0.0.0.0/0`. The `check` block also prints a warning in the plan.

   **What just happened?** The same plan JSON was judged by the policy. This is what the PR job does for every change.

### Part D: apply and verify

7. Apply the saved plan:

   ```bash
   terraform apply tfplan
   ```

   ✅ You should see: `Apply complete!` with outputs `network_name`, `instance_group`, `bucket_name`.

8. Check the VMs started (give them 2 to 3 minutes):

   ```bash
   gcloud compute instances list --project="$PROJECT_ID" --filter="name~capstone-dev"
   ```

   ✅ You should see: two VMs with only an internal IP (no external IP).

9. Reach the web page through IAP:

   ```bash
   VM=$(gcloud compute instances list --project="$PROJECT_ID" --filter="name~capstone-dev" --format="value(name)" | head -1)
   ZONE=$(gcloud compute instances list --project="$PROJECT_ID" --filter="name=$VM" --format="value(zone.basename())")
   gcloud compute start-iap-tunnel "$VM" 80 --local-host-port=localhost:8080 --zone="$ZONE" --project="$PROJECT_ID"
   ```

   In a second terminal: `curl http://localhost:8080`

   ✅ You should see: an HTML heading with the VM's host name and the assets bucket name.

   **What just happened?** The VM has no public IP, but IAP carried your request in after checking who you are. If this fails, the VM may still be installing nginx (it needs NAT), or your account needs the IAP tunnel user role; check the IAP docs.

10. See the remote state and its versions:

    ```bash
    gcloud storage ls --all-versions "gs://$STATE_BUCKET/capstone/platform/"
    ```

    ✅ You should see: one or more `default.tfstate` generations and a lock object only while a run is in progress.

### Part E: pipeline (read, do not run)

11. Read `pipeline/terraform.yml` and answer: where does the credential come from? What stops two applies at once? What blocks a bad firewall from merging? (Answers are in section 5.)

## 🧹 Clean up

**Order matters.** Destroy the platform first (it stores its state in the bucket), then bootstrap.

```bash
cd platform
terraform destroy -var="project_id=$PROJECT_ID" -var="web_cidr=$MY_IP"
rm -f tfplan bad.tfplan plan.json bad.json
rm -rf .terraform .terraform.lock.hcl

cd ../bootstrap
terraform destroy -var="project_id=$PROJECT_ID"
rm -rf .terraform .terraform.lock.hcl terraform.tfstate*
```

✅ You should see: `Destroy complete!` twice. Bootstrap uses `disable_on_destroy = false`, so the APIs stay enabled (harmless and free).

Finally check nothing is left: `gcloud compute instances list`, `gcloud compute routers list`, `gcloud storage buckets list`.

## ⚠️ Common mistakes

1. **Destroying bootstrap before the platform.** You lose the bucket that holds the platform state.
2. **Forgetting the backend values at init.** The empty `backend "gcs" {}` block needs `-backend-config`.
3. **Setting `web_cidr` to your home IP and expecting to open a page.** The VMs have no public IP. Use the IAP tunnel.
4. **Deleting bootstrap local state** before migrating or finishing the lab.
5. **Running in a real, shared project.** Use a throwaway project.
6. **Leaving the lab running.** NAT and VMs bill by the hour.
7. **Skipping `terraform show -json`** and so never learning what policy sees.
8. **Treating `check` as a hard stop.** It only warns.

## ✅ Check yourself

**Q1.** Why does bootstrap use local state?

<details><summary>Answer</summary>
The bucket that will store remote state does not exist yet. Local state breaks the circle; afterwards you may migrate it.
</details>

**Q2.** Why do the VMs have no external IP and how do they still install nginx?

<details><summary>Answer</summary>
To shrink the attack surface. Cloud NAT gives outbound-only internet, and private Google access covers Google APIs.
</details>

**Q3.** What is the difference between a `check` block and a variable `validation`?

<details><summary>Answer</summary>
`validation` is a hard error on input. A `check` is a warning on a condition at plan or apply time and never blocks.
</details>

**Q4.** Why apply a saved plan file?

<details><summary>Answer</summary>
So that what was reviewed and policy-checked is exactly what is applied, not a new plan that may differ.
</details>

**Q5 (architect).** Which parts of this capstone would you split into separate stacks in a real company, and why?

<details><summary>Answer</summary>
Bootstrap (seed project, tiny group), network (network team, high blast radius, slow change), and app compute/storage (product team, fast change). Each with its own state, service account and CODEOWNERS, connected by output contracts.
</details>

**Q6 (architect).** How do you stop a rogue PR from opening a firewall to the world even if CI policy is bypassed?

<details><summary>Answer</summary>
Defence in depth: hierarchical firewall policies and org policies set outside the app repo, least-privilege runner roles, audit logging with alerts on firewall changes, and branch protection with CODEOWNERS on network paths.
</details>

## 🎤 Interview questions

<details><summary>How do you bootstrap Terraform in a new GCP organisation?</summary>
A small seed project with a versioned state bucket, a runner service account, and APIs created by a local-state stack, then migrate. Add WIF for CI. Everything else goes through pipelines.
</details>

<details><summary>How does your pipeline authenticate to GCP?</summary>
Workload Identity Federation: GitHub issues an OIDC token; Google exchanges it for a short-lived token for a service account, restricted by repository and branch conditions. No key files.
</details>

<details><summary>What does your CI do on a pull request?</summary>
fmt, validate, plan saved to a file, plan JSON checked by policy, plan shown to reviewers. Apply happens only after merge, with an approval gate for prod.
</details>

<details><summary>Why Cloud NAT instead of public IPs?</summary>
Outbound-only access with no inbound exposure, and fewer public addresses to manage.
</details>

<details><summary>In which order do you destroy this platform and why?</summary>
Platform first, bootstrap last, because bootstrap holds the bucket with the platform state.
</details>

## 📚 Official docs

- [GCS backend](https://developer.hashicorp.com/terraform/language/backend/gcs)
- [Cloud NAT overview](https://cloud.google.com/nat/docs/overview)
- [IAP TCP forwarding](https://cloud.google.com/iap/docs/using-tcp-forwarding)
- [Shielded VM](https://cloud.google.com/compute/shielded-vm/docs/shielded-vm)
- [terraform show -json (plan representation)](https://developer.hashicorp.com/terraform/internals/json-format)
- [Conftest](https://www.conftest.dev/)
- [Google Cloud Foundation Toolkit](https://cloud.google.com/docs/terraform/blueprints/terraform-blueprints)

**Previous:** [22-best-practices-and-architecture-patterns](../22-best-practices-and-architecture-patterns/Readme.md)  |  **Next:** [24-advanced-interview-questions](../24-advanced-interview-questions/Readme.md)
