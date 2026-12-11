# GCP Compute Patterns: MIGs and Rollouts  🏗️

> Stop babysitting single VMs: run a self-healing, autoscaling fleet behind a load balancer, and change it safely with rolling and canary updates.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** small (3 tiny VMs plus a load balancer, a few cents per hour; destroy at the end)

## 🧠 The big idea (real-world analogy)

Think of **a fast-food chain that cooks from a recipe card**.

- The **recipe card** says exactly how to make one burger. You never edit a card that is already in use. If the recipe changes, you print a **new card**.
- The **manager** keeps exactly the right number of cooks on shift. If a cook goes home sick, the manager calls in a new one. If the lunch rush comes, the manager adds cooks.
- The **cashier** sends each customer to a cook who is ready. A cook who is not ready gets no customers.
- To roll out a new recipe, the manager swaps cooks **a few at a time**, so the restaurant never closes. For a risky recipe, the manager lets **one cook in four** try it first.

| Real world | Terraform / GCP |
|---|---|
| Recipe card | `google_compute_instance_template` (immutable) |
| Printing a new card | New template with a new name |
| Manager | Managed Instance Group (MIG) |
| Calling in a replacement | Auto-healing |
| Adding cooks at lunch | Autoscaler |
| Cashier | Load balancer (backend service) |
| "Is this cook ready?" | Health check |
| One cook in four tries the new recipe | Canary (`target_size` on a second `version`) |

> ⚠️ **Where the analogy breaks:** a manager can show a cook a new card mid-shift. GCP cannot. A VM never changes its template. A rollout means **new VMs replace old VMs**.

## 🤔 Why does this matter at scale?

Without these patterns, real teams hit the same walls:

- A single `google_compute_instance` dies at 3 a.m. and nobody notices until customers do.
- A "fix" is an SSH session. Now the VM is a **snowflake**: nobody can rebuild it.
- A template change makes Terraform say "destroy and create" on a template that a MIG still uses. The apply fails halfway.
- A bad release goes to 100% of servers at once because there was no canary.
- The health check passes while the app is broken, so the load balancer keeps sending traffic to dead servers.
- The firewall blocks Google's health probes, so every server looks unhealthy and the whole service returns 502.

## ⚡ In one minute

- A **template** describes one VM. It cannot be edited after creation.
- A **MIG** keeps N VMs alive, all built from a template.
- A **health check** decides if a VM is healthy. It feeds the load balancer **and** auto-healing.
- An **autoscaler** changes N based on load.
- An **update policy** controls how a template change rolls out (how many VMs at once).
- A **canary** is a second template that only a slice of the fleet runs.
- In Terraform, the glue is `create_before_destroy` plus `name_prefix` on the template.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Instance template** | A saved recipe for a VM (machine type, disk, network, startup script). Immutable. |
| **MIG** | Managed Instance Group. A fleet that Google keeps at the right size. |
| **Regional MIG** | A MIG that spreads VMs over several zones of one region. Survives a zone outage. |
| **Auto-healing** | Google recreates a VM when the health check says it is bad. |
| **Update policy** | The rules for rolling out a new template (surge, unavailable, replace or restart). |
| **Surge** | Extra VMs created temporarily during a rollout. |
| **Canary** | A small share of the fleet running the new version first. |
| **Backend service** | The load balancer's list of backends plus how to check them. |
| **Named port** | A label (`http`) for a port number, so the backend service can find the right port. |
| **Golden image** | A disk image with everything already installed. VMs boot ready. |
| **Startup script** | A script the VM runs at boot to install and start things. |

## 🛠️ Before you start

This module **assumes you already know**:

- Terraform basics: `init`, `plan`, `apply`, `destroy`, variables, outputs, `for_each`, `dynamic` blocks.
- What a VPC, subnet and firewall are (module 12 covers networking at scale).
- Basic `lifecycle` rules (module 07 covers them in depth).

You need:

- Terraform `>= 1.9` and a GCP **sandbox project** with billing on.
- The `gcloud` CLI logged in (`gcloud auth application-default login`).
- Permission to create Compute Engine resources in the project.

💰 **Cost:** 3 `e2-micro` VMs (the autoscaler minimum, one per zone), one global forwarding rule and some traffic. Think a few cents per hour. Check the Compute Engine pricing page for exact numbers. **Destroy when done.**

The code is in this folder: `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`.

## 1. Start small: why a template cannot be edited

Here is a template with one change we care about, the startup script:

```hcl
resource "google_compute_instance_template" "web" {
  name         = "web-template"      # fixed name: a trap, as you will see
  machine_type = "e2-micro"
  # ...
}
```

Line by line:

- `name = "web-template"` gives the template one fixed name.
- When you change `machine_type`, the provider cannot edit the template. It must **delete and create** a template.
- A MIG still points at the old template. Google refuses to delete a template that is in use.
- Terraform's default order is "destroy first, then create". The destroy fails. The apply stops halfway.

The fix has two parts:

```hcl
resource "google_compute_instance_template" "web" {
  name_prefix  = "web-"      # Terraform adds a random suffix: web-20261211...
  machine_type = "e2-micro"

  lifecycle {
    create_before_destroy = true   # build the new card BEFORE throwing the old one away
  }
}
```

- `name_prefix` lets two templates exist at once, because their names differ.
- `create_before_destroy` makes Terraform create the new template, repoint the MIG, and only then delete the old one.

> 💡 Rule of thumb: **anything that is immutable in the cloud and referenced by something else needs `name_prefix` + `create_before_destroy`.** Templates, SSL certificates, and target proxies follow this rule.

There is one more detail. `create_before_destroy` is **contagious** upward: Terraform applies it to resources that the template depends on, in the sense that they must also be replaceable first. Keep the template's dependencies stable (network, service account) so you do not trigger a chain of replacements.

## 2. A regional MIG

```hcl
resource "google_compute_region_instance_group_manager" "web" {
  name               = "tf-mig-mig"
  region             = var.region
  base_instance_name = "tf-mig"

  version {
    name              = "stable"
    instance_template = google_compute_instance_template.web["stable"].self_link_unique
  }

  named_port {
    name = "http"
    port = 80
  }
}
```

Line by line:

- **Regional** means the VMs spread across 3 zones. One zone can fail and the service lives. A *zonal* MIG (`google_compute_instance_group_manager`) is cheaper but lives in one zone.
- `base_instance_name` is the prefix for VM names (`tf-mig-x7k2`).
- `self_link_unique` points at **one exact template**. A plain `self_link` can be ambiguous if a template name is reused. Use the unique one for rollouts.
- `named_port` tells the load balancer "when I say `http`, I mean port 80".
- There is **no `target_size`** in our code. The autoscaler owns the size. If you set both, they fight.

### The picture

```mermaid
flowchart LR
  U[Users] --> FR[Forwarding rule<br/>public IP]
  FR --> P[HTTP proxy]
  P --> UM[URL map]
  UM --> BS[Backend service<br/>+ health check]
  BS --> MIG[Regional MIG]
  MIG --> Z1[VM zone a]
  MIG --> Z2[VM zone b]
  MIG --> Z3[VM zone c]
  AS[Autoscaler] -. sets size .-> MIG
  HC[Health check] -. auto-heal .-> MIG
```

## 3. Health checks: one check, two jobs

```hcl
resource "google_compute_health_check" "web" {
  name                = "tf-mig-hc"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = 80
    request_path = "/"
  }
}
```

- Every 10 seconds, Google probes `/` on port 80.
- 3 failures in a row means **unhealthy**. 2 successes in a row means **healthy** again.
- Unhealthy VMs get **no load-balancer traffic**.
- The same check is also used for **auto-healing** (`auto_healing_policies`): an unhealthy VM is **deleted and recreated**.

Two traps:

1. **Firewall.** Probes come from `130.211.0.0/22` and `35.191.0.0/16`. Our firewall rule allows them. Forget it and every VM looks dead.
2. **Initial delay.** `initial_delay_sec = 120` gives a new VM time to boot. If you set it too low, auto-healing kills VMs that are still starting, forever. This is called a **boot loop**.

> 💡 Use a health endpoint that checks the app's real dependencies (but not too deeply). A `/` that always returns 200 hides broken databases. A check that calls five downstream services can take the whole fleet down when one of them is slow.

## 4. Autoscaling

```hcl
resource "google_compute_region_autoscaler" "web" {
  name   = "tf-mig-autoscaler"
  region = var.region
  target = google_compute_region_instance_group_manager.web.id

  autoscaling_policy {
    min_replicas    = var.min_replicas
    max_replicas    = var.max_replicas
    cooldown_period = 90

    cpu_utilization {
      target = 0.6
    }
  }
}
```

- The autoscaler aims for **60% average CPU**.
- `cooldown_period` is how long Google waits after a VM starts before trusting its CPU numbers. Match it to your real boot time.
- `min_replicas = 3` for a regional MIG means one VM per zone. With a smaller minimum, you do not use all zones.
- The autoscaler changes the **MIG size**, not Terraform state. That is why we do not set `target_size`: it would show as drift on every plan.

Other signals exist: load balancer utilization, Cloud Monitoring metrics, schedules. CPU is the simplest, and often the worst signal for I/O-heavy apps. Check the docs for the current list.

## 5. Rolling updates: the update policy

```hcl
update_policy {
  type                           = "PROACTIVE"
  minimal_action                 = "REPLACE"
  replacement_method             = "SUBSTITUTE"
  max_surge_fixed                = 3
  max_unavailable_fixed          = 0
  instance_redistribution_type   = "PROACTIVE"
  most_disruptive_allowed_action = "REPLACE"
}
```

What each line means:

| Setting | Meaning |
|---|---|
| `type = "PROACTIVE"` | Start replacing VMs **as soon as** the template changes. `OPPORTUNISTIC` waits for you or for natural VM recreation. |
| `minimal_action = "REPLACE"` | At least delete and recreate each VM (not just restart). Needed when the template changed. |
| `replacement_method = "SUBSTITUTE"` | New VM gets a **new name**. `RECREATE` reuses the name, so there is a gap. |
| `max_surge_fixed = 3` | Up to 3 extra VMs may exist during the rollout. For a regional MIG this must be at least the number of zones, or 0. |
| `max_unavailable_fixed = 0` | Never go below the target size. Capacity never drops. |

How a rollout runs with these values:

```text
steady:    [A1] [A2] [A3]
surge:     [A1] [A2] [A3] [B1] [B2] [B3]     <- 3 new VMs boot, must become healthy
drain:          [A2] [A3]  ... old ones removed as new ones pass health checks
done:      [B1] [B2] [B3]
```

The trade-off:

- **High surge, zero unavailable** = fast and safe, but costs extra VMs for a few minutes and needs spare quota.
- **Low surge, some unavailable** = cheap, but the service runs below capacity during the rollout.

Quota is the hidden limit. A surge of 3 needs room for 3 more VMs, 3 more disks and 3 more IP addresses. If quota is full, the rollout stalls.

## 6. Canary: a second version for a slice of the fleet

Our code builds one template **per version** with `for_each`:

```hcl
locals {
  versions = merge(
    { stable = var.stable_version },
    var.canary_version == null ? {} : { canary = var.canary_version },
  )
}
```

- `stable` always exists.
- `canary` exists only when you set `canary_version`.

And the MIG adds a second `version` block only when asked:

```hcl
dynamic "version" {
  for_each = var.canary_version == null ? [] : [1]

  content {
    name              = "canary"
    instance_template = google_compute_instance_template.web["canary"].self_link_unique

    target_size {
      percent = var.canary_percent
    }
  }
}
```

Rules from the API:

- With **two** versions, only one may leave out `target_size`. That one takes "the rest". Here it is `stable`.
- `percent = 25` with 4 VMs gives 1 canary VM. Percentages round, so tiny fleets give coarse splits.
- To **promote**: set `stable_version` to the new value and `canary_version` back to `null`. The whole fleet rolls to the new template.
- To **roll back**: set `canary_version = null`. The canary VMs are replaced by stable ones.

> ⚠️ A canary only helps if you **watch it**. A canary nobody compares to stable is just a slow rollout. Tie it to metrics (error rate, latency) and a human or automated gate.

## 7. Startup script or golden image?

Our template uses a tiny startup script. It is easy to read, but it has costs at scale.

| Approach | Pros | Cons | Choose when |
|---|---|---|---|
| **Startup script** | Simple. No image pipeline. | Slow boot. Fails if the internet or a package mirror is down. Each VM can end up different. | Demos, tiny fleets, glue steps |
| **Golden image** (Packer or Image Builder) | Fast boot. Identical VMs. Works offline. Scan once. | Needs an image pipeline and a cleanup of old images. | Production fleets, fast autoscaling |
| **Container on Container-Optimized OS** | Image is the app. Small OS. Easy rollbacks. | Another runtime to learn. | Single-container services |
| **Startup script that only pulls config** | Mix: image has software, script sets environment. | Two places to look when it breaks. | Most real fleets |

In Terraform, a golden image shows up as `source_image = data.google_compute_image.app.self_link` or an image **family**. Remember: if the image family points to a new image, the template does **not** change by itself. Terraform sees the same family string, so nothing rolls out. Pin to a **specific image name** (or resolve it through a data source) so a new image causes a visible plan.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| Single `google_compute_instance` | Simplest. Stable name and IP. | No healing, no scaling, manual updates. | Pets that truly are unique (a bastion, a license server) |
| Zonal MIG | Cheap. Healing and rolling updates. | One zone outage takes you down. | Dev, test, internal tools |
| **Regional MIG** | Survives a zone outage. Even spread. | Min size 3 for even spread. Surge must be at least 3. More quota. | Production web and API tiers |
| Stateful MIG | Keeps disks, names, IPs across recreation. | Slower updates. More rules. | Databases and caches on VMs (usually avoid) |
| **Cloud Run** | No servers. Scales to zero. Simple rollouts with traffic splitting. | Container only. Limits on long jobs and special hardware. | Stateless HTTP workloads (often the better choice) |
| GKE | Rich scheduling, many services in one cluster. | Cluster to run and upgrade (module 15). | Many services, platform teams |

### Failure modes and blast radius

- **Bad template, `PROACTIVE` policy, no canary:** the whole fleet rolls to a broken version. Blast radius: 100% of the service. Mitigate with canary, `max_unavailable_fixed = 0` (so old VMs stay until new ones are healthy), and a real health check.
- **Health check too strict:** a slow dependency makes every VM "unhealthy". Auto-healing deletes them all at once. A self-inflicted outage. Keep checks shallow, and cap the damage with `max_unavailable` rules on auto-healing where your design allows.
- **Health check too weak:** broken VMs keep getting traffic.
- **Boot loop:** `initial_delay_sec` shorter than boot time.
- **Quota exhausted mid-rollout:** half the fleet on v1, half on v2, stuck. Check quota **before** rolling out.
- **Template deleted by hand or by a bad plan:** the MIG cannot create new VMs. Existing ones live on until they are replaced.
- **Autoscaler and `target_size` both set:** perpetual drift and a tug of war.

### Limits and Terraform behaviours to remember

- Templates are immutable. Plan on `name_prefix` + `create_before_destroy` every time.
- A template deletion fails while a MIG references it. If a plan fails with "resource in use", the MIG update might still be in progress. Re-apply after it settles.
- By default Terraform does not wait for the rollout to finish. The provider has arguments (for example `wait_for_instances` and a status to wait for) that make an apply wait for the group to become stable. Check the provider docs for the exact names and trade-offs: waiting makes pipelines honest but slower.
- An `update_policy` change by itself does **not** roll out anything. Only a version change does.

### Security

- VMs have **no external IP**. Only the load balancer is public.
- Each fleet gets its **own service account** with minimal roles (module 14), never the default compute service account.
- **Shielded VM** settings are on in the template.
- Prefer **IAP** or no SSH at all. Debug with logs, not shells.
- Firewall rules use **tags or service accounts** as targets, not "all instances".

### Cost

- Autoscaling `min_replicas` is your **floor cost**. Set it from real traffic, not fear.
- A surge during rollouts costs a few minutes of extra VMs. It is cheap compared to an outage.
- Spot VMs (`scheduling { provisioning_model = "SPOT" }` in the template) can cut cost for fault-tolerant tiers. Check the docs for the exact block in your provider version.
- Idle load balancer rules cost money even with no traffic. Destroy sandboxes.

### Anti-patterns

- Editing a VM by hand inside a MIG. The next recreate throws your change away.
- Fixed template names with no `create_before_destroy`.
- A `latest` image family that silently changes.
- Setting both `target_size` and an autoscaler.
- Health checks that depend on the entire world.
- One giant startup script that downloads from the internet at boot, with no retries.

### What big teams do

- Build **golden images** in a pipeline, scan them, and publish a new image name per build.
- Put the template, MIG, autoscaler and health check behind **one reviewed module**. App teams pass a few inputs (image, size, machine type).
- Roll out with a **canary stage and a metric gate**, then promote. Often by a pipeline that changes `stable_version`, never by hand.
- Prefer Cloud Run or GKE for new stateless services, and keep MIGs for things that really need VMs.

## 🧪 Hands-on

> 💰 Small cost. Replace `YOUR_PROJECT_ID` with your sandbox project. Everything below is run from this folder.

1. **Init and validate.**

   ```bash
   terraform init
   terraform validate
   ```

   ✅ You should see: `Success! The configuration is valid.`

2. **Plan and read it.**

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID
   ```

   ✅ You should see about 15 resources to add. Look for `name_prefix` on the template (name is "known after apply") and no `target_size` on the MIG.

3. **Apply.**

   ```bash
   terraform apply -var project_id=YOUR_PROJECT_ID
   ```

   Type `yes`. It takes a few minutes.

   ✅ You should see an output `load_balancer_ip`.

   **What just happened?** Terraform made a network, a firewall, one template, a health check, a regional MIG, an autoscaler, and the load balancer chain. Google then booted 3 VMs, one per zone.

4. **Wait for the VMs, then test.** The load balancer can take 5 to 10 minutes to start routing.

   ```bash
   LB_IP=$(terraform output -raw load_balancer_ip)
   gcloud compute instance-groups managed list-instances tf-mig-mig --region us-central1
   curl -s http://$LB_IP/
   ```

   ✅ You should see `hello from version v1 on tf-mig-...`.

5. **Start a canary.** Change nothing in the files. Pass variables:

   ```bash
   terraform plan -var project_id=YOUR_PROJECT_ID -var canary_version=v2 -var canary_percent=25
   ```

   ✅ You should see a **second template** created for `canary` and the MIG updated in place. The stable template is **not** replaced.

   Apply the same command with `apply` instead of `plan`. Then call the load balancer many times:

   ```bash
   for i in $(seq 1 20); do curl -s http://$LB_IP/; done | sort | uniq -c
   ```

   ✅ After the rollout settles (a few minutes) you should see mostly v1 lines and some v2 lines. One VM in four runs v2.

   **What just happened?** The MIG has two `version` blocks. Google replaced one VM using the canary template and left the rest on stable.

6. **Promote the canary.** Make v2 the stable version and remove the canary:

   ```bash
   terraform apply -var project_id=YOUR_PROJECT_ID -var stable_version=v2
   ```

   ✅ In the plan you should see the `stable` template **replaced** (new name, create before destroy), the canary template destroyed, and the MIG updated. After a few minutes all replies say v2.

   **What just happened?** The stable slot got a new template. Terraform created it first, repointed the MIG, and removed the old template last. The rolling update swapped VMs with surge 3 and 0 unavailable, so the load balancer always had healthy servers.

7. **Break it on purpose (optional).** Delete one VM in the console. Watch the MIG recreate it within a minute or two. That is auto-healing and the MIG's target size at work.

## 🧹 Clean up

```bash
terraform destroy -var project_id=YOUR_PROJECT_ID
```

✅ You should see `Destroy complete!`. If the first attempt fails with "resource in use" on a network or template, wait a minute for the MIG deletion to finish and run it again. Then check the console: no forwarding rule, no VMs left.

## ⚠️ Common mistakes

1. **Fixed template `name`** with no `create_before_destroy`. The apply fails with "in use".
2. **Forgetting the probe firewall rule.** Every backend shows unhealthy, the load balancer returns 502.
3. **`target_size` plus autoscaler.** Constant drift.
4. **`initial_delay_sec` too small.** Auto-healing kills VMs that are still booting.
5. **`max_surge_fixed` lower than the zone count** on a regional MIG. The API rejects it.
6. **Relying on an image family** and expecting a rollout when the family moves. Nothing changes in the plan.
7. **Running out of quota in the middle of a rollout.** Check quota first.
8. **Using the default compute service account** with broad `cloud-platform` rights for everything.
9. **Treating a canary as a safety net** without comparing metrics.

## ✅ Check yourself

**Practitioner**

1. Why does the template use `name_prefix` and not `name`?

<details><summary>Answer</summary>
A template cannot be edited. A change means a new template. With a fixed name, Terraform would have to delete the old one first, and Google refuses while a MIG uses it. A prefix gives each template a unique name, so the new one exists before the old one is deleted.
</details>

2. What does `max_unavailable_fixed = 0` give you, and what does it cost?

<details><summary>Answer</summary>
Capacity never drops below the target during a rollout, because new VMs must be healthy before old ones leave. The cost is surge: extra VMs (and quota) for a few minutes.
</details>

3. Why is there no `target_size` on the MIG?

<details><summary>Answer</summary>
The autoscaler owns the size. If Terraform also sets it, the two fight and every plan shows a change.
</details>

4. All backends show UNHEALTHY right after apply, but the VMs boot fine. What do you check first?

<details><summary>Answer</summary>
The firewall rule for Google's probe ranges (130.211.0.0/22 and 35.191.0.0/16) on the right port and the right tag. Then the health check path and port, and whether the app is really listening.
</details>

**Architect**

5. Your team wants every release to go 100% at once to "move fast". What do you propose and why?

<details><summary>Answer</summary>
A pipeline that rolls out a canary slice, compares error rate and latency against stable for a set time, then promotes or rolls back automatically. It keeps speed (no human in the happy path) and limits blast radius to the canary share. Also: surge with zero unavailable, a meaningful health check, and quota checks before the rollout.
</details>

6. When would you not use a MIG for a new stateless web service?

<details><summary>Answer</summary>
Usually when Cloud Run fits: no VMs to patch, scaling to zero, built-in revisions and traffic splitting. Use a MIG when you need VM-level control (custom kernels, special hardware, licensed software, very long-lived connections) or you are lifting an existing VM workload.
</details>

## 🎤 Interview questions

<details><summary>1. How do you roll out a template change to a MIG with no downtime?</summary>

Create a new template (`name_prefix` with `create_before_destroy`), point the MIG at it, and use a `PROACTIVE` update policy with `max_unavailable = 0` and enough surge. Health checks and `initial_delay` make sure new VMs are ready before old ones are removed.
</details>

<details><summary>2. Difference between PROACTIVE and OPPORTUNISTIC updates?</summary>

PROACTIVE starts replacing VMs as soon as the version changes. OPPORTUNISTIC only changes VMs when they are recreated for other reasons or when someone triggers an update. OPPORTUNISTIC is gentler but leaves a mixed fleet for a long time.
</details>

<details><summary>3. How do you do a canary on a MIG in Terraform?</summary>

Two `version` blocks. The canary one has `target_size` (fixed or percent). The other has none and takes the rest. Promote by moving the canary template into the stable slot and removing the canary block.
</details>

<details><summary>4. Why do health checks for load balancing and auto-healing sometimes need different settings?</summary>

Load balancing wants fast removal from rotation (cheap, reversible). Auto-healing deletes VMs (expensive, slow). Many teams use a lenient auto-healing check with a long initial delay and a quick load-balancer check, to avoid mass deletion during a short dependency blip.
</details>

<details><summary>5. A plan wants to replace the template and the MIG. Why is that dangerous?</summary>

Replacing the MIG deletes all its VMs at once. That is an outage. It usually means an immutable argument on the MIG changed (such as the name or region). Fix the code so only the `version` block changes, or plan a migration to a new MIG behind the load balancer.
</details>

<details><summary>6. Startup script or golden image?</summary>

Golden images boot faster and are identical, which matters for autoscaling and incident response. Startup scripts are fine for small things. Pin the image to a specific name so new images cause a reviewed rollout.
</details>

## 📚 Official docs

- Instance templates: https://cloud.google.com/compute/docs/instance-templates
- Managed instance groups and rolling updates: https://cloud.google.com/compute/docs/instance-groups/rolling-out-updates-to-managed-instance-groups
- Autoscaling groups of instances: https://cloud.google.com/compute/docs/autoscaler
- Health checks overview: https://cloud.google.com/load-balancing/docs/health-check-concepts
- Provider resource `google_compute_region_instance_group_manager`: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_instance_group_manager
- Provider resource `google_compute_instance_template`: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_template
- Terraform `lifecycle` meta-argument: https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle

**Previous:** [12-gcp-networking-at-scale](../12-gcp-networking-at-scale/Readme.md)  |  **Next:** [14-gcp-iam-and-storage-governance](../14-gcp-iam-and-storage-governance/Readme.md)
