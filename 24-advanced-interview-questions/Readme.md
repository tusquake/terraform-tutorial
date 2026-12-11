# Advanced Terraform Interview Questions  🏗️

> About 120 questions, grouped by topic and ordered from intermediate to architect, with short answers hidden until you click.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~120 min (spread over several days) | **Cost:** free (reading only)

## 🧠 The big idea (real-world analogy)

Think of **a driving test with a hazard perception part**.

The easy part is "what does this sign mean". The hard part is "what would you do if a ball rolled into the road?". Senior interviews are the second kind: they care about how you think, what you check first, and what you protect.

| Driving test | This page |
| --- | --- |
| Road signs | Definition questions |
| Hazard perception | Scenario questions |
| Examiner follows up "why?" | Interviewer asks about trade-offs |
| Practice drives | The hands-on modules |

> ⚠️ **Where the analogy breaks:** there is no single right route in a driving test hazard clip, but there is a safe one. In Terraform interviews there are often several valid designs. A good answer names the options, picks one, and says what would change the choice.

## 🤔 Why does this matter at scale?

Interviewers hiring for platform roles are not testing command memory. They want to know whether you can:

- keep a shared estate safe while many people change it;
- recover when something breaks;
- explain trade-offs to people who do not write Terraform.

Candidates who only know commands struggle at "how would you design it for 40 teams".

## ⚡ In one minute

- Read each question, **answer out loud**, then open the answer.
- Answers are short. In an interview, add **one example** and **one trade-off**.
- Sections 1 to 6 are knowledge. Section 7 is scenarios: practise "first I would check, then I would..."
- If you do not know, say how you would find out (plan, state, docs, logs).

## 📖 Words you'll see

| Word | Meaning |
| --- | --- |
| **Blast radius** | How much can break from one mistake |
| **Contract** | Outputs or variables other code depends on |
| **Drift** | Real infrastructure differs from code or state |
| **Paved road** | The supported, easy way to do something |
| **WIF** | Workload Identity Federation: keyless CI authentication |
| **Policy as code** | Rules that are checked automatically against a plan |

## 🛠️ Before you start

This page assumes you have worked through the track or know the basics already: init/plan/apply, state, variables, simple modules. It does not re-teach them. Module numbers in brackets point to the lesson to revisit. No cost, no setup.

## 📑 Topics

1. Internals and state (Q1 to Q20) - modules 01, 02
2. Backends, environments and scale (Q21 to Q38) - modules 03, 04, 19
3. Modules, types, loops and lifecycle (Q39 to Q58) - modules 05, 06, 07
4. Providers, secrets and integrations (Q59 to Q76) - modules 08, 09, 10
5. GCP architecture (Q77 to Q96) - modules 11 to 15
6. Testing, policy, CI/CD, operations and upgrades (Q97 to Q112) - modules 16 to 18, 20, 21
7. Scenarios (Q113 to Q124) - everything

---

## 1. Internals and state

<details><summary>Q1. What are the main parts of Terraform at runtime?</summary>

Terraform core (the CLI: config parsing, graph, plan and apply engine) and provider plugins (separate processes that talk to cloud APIs). Core and providers talk over gRPC. Core never calls the cloud directly. (Module 01)
</details>

<details><summary>Q2. Why does Terraform use a dependency graph?</summary>

Resources reference each other. Terraform builds a directed acyclic graph from those references, walks it, and runs independent nodes in parallel (default 10 at once, `-parallelism`). Destroy walks the same graph in reverse.
</details>

<details><summary>Q3. What is the difference between a plan and an apply?</summary>

Plan compares config, state and (after refresh) real objects, and produces a set of proposed actions. Apply executes them. A saved plan file (`-out`) lets you apply exactly what was reviewed.
</details>

<details><summary>Q4. What does the refresh step do and when would you skip it?</summary>

It reads real objects to update state before planning. Skip with `-refresh=false` only for speed in controlled cases, for example fast PR feedback. It hides drift, so keep a scheduled full plan.
</details>

<details><summary>Q5. What is `terraform plan -refresh-only` for?</summary>

It shows drift (differences between state and reality) and lets you accept it into state with apply, without proposing config changes. It replaced the old `terraform refresh` command.
</details>

<details><summary>Q6. What does the state file store, and why is it needed?</summary>

A mapping from config addresses to real object ids plus the last known attributes and metadata. Needed to know what you own, to compute diffs, to order deletes, and to speed up planning.
</details>

<details><summary>Q7. Why can state contain secrets?</summary>

State stores resource attributes in plain JSON, including passwords, keys or tokens a provider returns or you passed as arguments. `sensitive` only hides values in CLI output. Protect state with encryption and access control. (Module 09)
</details>

<details><summary>Q8. What is the `.terraform.lock.hcl` file?</summary>

It pins exact provider versions and checksums chosen at `init`. Commit it so everyone and CI install the same provider builds. Update with `init -upgrade`; add platforms with `terraform providers lock`.
</details>

<details><summary>Q9. What is stored in the `.terraform` directory?</summary>

Downloaded provider binaries, downloaded modules and backend configuration cache. It is local, not committed, and can be deleted and rebuilt with `init`.
</details>

<details><summary>Q10. What is the `moved` block?</summary>

A declaration that an address changed (rename, move into a module, count to for_each). Terraform updates state addresses without destroying anything. Keep it for a release cycle if others consume the code. (Module 02, 20)
</details>

<details><summary>Q11. What is the `removed` block and how does it differ from `state rm`?</summary>

`removed` (1.7+) in code says "stop managing this", with `lifecycle { destroy = false }` to keep the real object. It is reviewable and applies in every environment. `state rm` is a manual one-state action.
</details>

<details><summary>Q12. How do `import` blocks improve on `terraform import`?</summary>

They are config, shown in the plan, reviewable, repeatable, support `for_each` (1.7+), and can generate starter code with `-generate-config-out`.
</details>

<details><summary>Q13. What are the limits of `-generate-config-out`?</summary>

It writes a draft only for new import blocks, to a new file; the draft contains noise (defaults, computed values) and must be cleaned until plan shows no changes. Some resources cannot be imported at all.
</details>

<details><summary>Q14. When is `terraform state mv` still the right tool?</summary>

Moving between different state files (`-state-out`), or one-off fixes where a `moved` block cannot express it. Back up first and run plan after.
</details>

<details><summary>Q15. What is drift and how do you detect it?</summary>

Real infrastructure changed outside Terraform. Detect with `plan -refresh-only` or a plain plan on a schedule, using `-detailed-exitcode` (2 means changes). Alert the owning team. (Module 18)
</details>

<details><summary>Q16. How would you recover a deleted or corrupted state?</summary>

Restore a previous object version from a versioned bucket, plan, and review. If none exists, rebuild with import blocks. Stop pipelines and take a copy before manual edits. (Module 21)
</details>

<details><summary>Q17. What is `errored.tfstate`?</summary>

A local file Terraform writes if it fails to save state remotely after an apply. Keep it and push it with `terraform state push` once the backend is available.
</details>

<details><summary>Q18. How do you see what Terraform will do in machine-readable form?</summary>

`terraform plan -out=tfplan` then `terraform show -json tfplan`. Policy tools and scripts read this JSON (`resource_changes`, `change.actions`).
</details>

<details><summary>Q19. How does `terraform_data` differ from `null_resource`?</summary>

`terraform_data` is built in (no provider to download), has `input`/`output`, and supports `triggers_replace`. It is the modern replacement for `null_resource` for most uses.
</details>

<details><summary>Q20. What does `terraform graph` show and when is it useful?</summary>

The dependency graph in DOT format. Useful to find unexpected dependencies, cycles and why something is slow or ordered oddly. Render with Graphviz.
</details>

---

## 2. Backends, environments and scale

<details><summary>Q21. How does state locking work on GCS?</summary>

The GCS backend creates a lock object next to the state using an atomic "only if it does not exist" write. If it already exists, others fail or wait (`-lock-timeout`). `force-unlock` deletes the object. (Module 03)
</details>

<details><summary>Q22. How should the state bucket be configured?</summary>

Versioning on, uniform bucket-level access, public access prevention, tight IAM (runner service account plus a small admin group), optional CMEK, lifecycle rule for old versions, audit logging, and ideally a separate admin project.
</details>

<details><summary>Q23. How do you migrate from local to remote state?</summary>

Add the backend block, run `terraform init -migrate-state`, confirm, then check with `state list` and a plan that shows no changes. Keep a copy of the old state until verified.
</details>

<details><summary>Q24. What is a partial backend configuration?</summary>

`backend "gcs" {}` with bucket and prefix passed at init via `-backend-config`. It keeps code reusable across environments, because backend blocks cannot use variables.
</details>

<details><summary>Q25. Why can't a backend block use variables?</summary>

The backend is needed before variables and the rest of the config are evaluated. Use `-backend-config` files or flags instead.
</details>

<details><summary>Q26. Compare terraform_remote_state, data sources and published outputs for cross-stack data.</summary>

Remote state: typed and easy, but the reader gets access to the whole state. Data source: least privilege, relies on names or labels. Published parameters: explicit versioned contract, extra moving part. Across trust boundaries, avoid remote state. (Module 19)
</details>

<details><summary>Q27. Workspaces vs directories per environment: what do you pick for prod?</summary>

Directories (or separate stacks) with separate state, credentials and review. Workspaces share code and backend, are easy to mix up, and are poor for prod isolation. They suit short-lived copies of the same environment. (Module 04)
</details>

<details><summary>Q28. What is the main risk of workspaces?</summary>

Applying to the wrong one because the active workspace is invisible in the code. Also all workspaces share the same backend credentials.
</details>

<details><summary>Q29. How do you promote a change from dev to prod?</summary>

Same module version, different inputs. Merge to a branch or tag, apply dev, verify, apply staging, then prod, each with its own approval. Never edit prod differently from dev.
</details>

<details><summary>Q30. How do you keep environments from drifting apart?</summary>

Environments call the same module versions with small input differences, a CI check compares module versions across envs, and scheduled plans catch console changes.
</details>

<details><summary>Q31. How do you decide where to split state?</summary>

By lifecycle (how often it changes), blast radius, ownership, permissions and plan time. Foundation, platform, app layers is the common cut. (Module 19)
</details>

<details><summary>Q32. What goes wrong with one huge state?</summary>

Slow plans, lock contention, large review diffs, all-or-nothing permissions, scary upgrades, and a large blast radius.
</details>

<details><summary>Q33. What goes wrong with too many tiny states?</summary>

Many contracts to keep stable, ordering problems, more pipelines, harder refactors across stacks, and unclear ownership of the glue.
</details>

<details><summary>Q34. Monorepo or polyrepo for Terraform?</summary>

Monorepo with CODEOWNERS and path-based CI suits platform-led organisations. Modules often live in separate tagged repos. Polyrepo suits autonomous teams with strict boundaries. The hybrid is most common.
</details>

<details><summary>Q35. What does Terragrunt give you over plain Terraform?</summary>

Generated backend and provider config, dependency blocks with ordering, `run --all` (older: `run-all`) across stacks, and less repetition. It adds another tool and layer to debug.
</details>

<details><summary>Q36. What are Terraform Stacks?</summary>

An HCP Terraform feature where you define components (modules) and deployments in `.tfcomponent.hcl` and `.tfdeploy.hcl` files so the platform orders and runs many linked instances. Check the docs for current status and limits.
</details>

<details><summary>Q37. How do you speed up a slow plan?</summary>

Split the state first. Then tune `-parallelism` within quotas, use `-refresh=false` for PR feedback plus scheduled full plans, reduce data sources, and avoid heavy provisioners. Avoid routine `-target`.
</details>

<details><summary>Q38. Why is `-target` discouraged?</summary>

It plans only part of the graph, so state and config can disagree and dependencies can be skipped. It is meant for exceptional repair situations.
</details>

---

## 3. Modules, types, loops and lifecycle

<details><summary>Q39. What makes a good module boundary?</summary>

One clear job, a small typed interface, outputs that act as a contract, and a lifecycle shared by its resources. If a module needs 50 variables or knows about unrelated things, split it. (Module 05)
</details>

<details><summary>Q40. Composition vs inheritance in modules?</summary>

Terraform has no inheritance. Compose small modules in a root or a wrapper module. Avoid "mega modules" with flags for every case.
</details>

<details><summary>Q41. Why should modules not contain provider blocks?</summary>

A module with its own provider config cannot be removed cleanly (provider config must still exist) and cannot use `for_each`/`count`. Callers pass providers with `providers = { ... }` and the module declares `configuration_aliases`.
</details>

<details><summary>Q42. How do you validate module input?</summary>

Typed variables, `validation` blocks for single values, and `precondition` blocks (in resources, data or outputs) for rules across inputs. Fail early with clear messages.
</details>

<details><summary>Q43. What does `optional()` in an object type do?</summary>

It marks an attribute optional and lets you set a default: `optional(number, 3)`. It makes object variables flexible without breaking callers when you add fields.
</details>

<details><summary>Q44. Why are outputs "a contract"?</summary>

Consumers depend on their names and types. Renaming or removing breaks them. Add freely, deprecate slowly, document each, and prefer object outputs you can extend.
</details>

<details><summary>Q45. How do you version modules?</summary>

Git tags (`?ref=v1.4.0`) or a registry (`version = "~> 1.4"`) with semver and a changelog. Pin in prod. Breaking changes mean a major version, with `moved` blocks for renames.
</details>

<details><summary>Q46. How do you test a module?</summary>

`terraform validate`, `fmt`, tflint, `terraform test` with plan-mode tests and mock providers for fast checks, apply-mode tests in a sandbox for real behaviour, and example configs in CI. (Module 16)
</details>

<details><summary>Q47. `count` vs `for_each`: when is each right?</summary>

`for_each` over a map or set with stable keys for almost everything; `count` for an on/off switch (0 or 1). `count` with a list makes instances depend on position, so removing the first item shifts the rest.
</details>

<details><summary>Q48. What is a key stability trap in `for_each`?</summary>

Keys that change (derived from names, indexes, or values known only after apply) cause replacements. Keys must be known at plan time and stable across edits.
</details>

<details><summary>Q49. Why does `for_each` fail with "value depends on resource attributes that cannot be determined until apply"?</summary>

The keys come from something unknown at plan time (for example a resource id). Use stable static keys, or restructure so keys come from input values.
</details>

<details><summary>Q50. How do you turn a list of objects into a map for `for_each`?</summary>

`{ for o in var.items : o.name => o }`. Ensure the key is unique and stable. Use `flatten` first when nesting.
</details>

<details><summary>Q51. What do `flatten`, `setproduct` and `merge` do in real configs?</summary>

`flatten` turns nested lists into one list (for nested loops). `setproduct` gives all combinations (for example env x region). `merge` combines maps, later keys win (defaults plus overrides).
</details>

<details><summary>Q52. `try` and `can`?</summary>

`try(expr, fallback)` returns the first expression that works. `can(expr)` is a boolean "does this evaluate without error" (used in validation). Overuse hides real mistakes.
</details>

<details><summary>Q53. When are `dynamic` blocks a good idea?</summary>

When a nested block repeats a variable number of times from data (for example several `ingress` rules). Avoid them for fixed blocks; they hurt readability.
</details>

<details><summary>Q54. Implicit vs explicit dependencies?</summary>

Implicit: referencing another resource's attribute creates an edge. Explicit: `depends_on` for hidden dependencies. `depends_on` on modules can make many values unknown and widen replans, so use it sparingly. (Module 07)
</details>

<details><summary>Q55. How do you do zero-downtime replacement?</summary>

`create_before_destroy = true`, unique names (`name_prefix`), a health-checked rolling update in the MIG, and attachments that can hold both versions during the swap. (Module 13)
</details>

<details><summary>Q56. `prevent_destroy` vs `deletion_protection`?</summary>

`prevent_destroy` is a Terraform check that makes plan fail if a destroy is needed (it does not stop console deletion and disappears if you remove the block). `deletion_protection` is a provider/cloud setting enforced by the API. Use both on data resources.
</details>

<details><summary>Q57. When would you use `ignore_changes`, and what is the risk?</summary>

For attributes managed elsewhere (autoscaler size, labels added by a platform). The risk is hiding real drift on those fields. Keep the list narrow and comment why.
</details>

<details><summary>Q58. Preconditions, postconditions and `check` blocks?</summary>

Preconditions validate assumptions before a resource is used; postconditions verify results after; both can fail the run. `check` blocks run assertions that produce warnings and never block, good for health or soft rules. (Module 07)
</details>

---

## 4. Providers, secrets and integrations

<details><summary>Q59. How do provider aliases work?</summary>

`provider "google" { alias = "eu" ... }` creates a second configuration. Resources choose it with `provider = google.eu`. Modules get them through `providers = { google = google.eu }`. (Module 08)
</details>

<details><summary>Q60. Can you loop over providers with `for_each`?</summary>

Not in Terraform's classic model: provider configs are static. For many regions or projects, use a module per target with passed providers, generate code, or use Stacks. OpenTofu added provider `for_each` (check its docs).
</details>

<details><summary>Q61. What is `google` vs `google-beta`?</summary>

`google-beta` exposes features still in preview. Resources or arguments that exist only in beta need `provider = google-beta`. Mixing them is common; keep versions aligned.
</details>

<details><summary>Q62. How should CI authenticate to GCP?</summary>

Workload Identity Federation with OIDC from the CI system, mapped to a service account with least privilege, no JSON keys. Restrict by repo and branch in the provider's attribute condition. (Module 18)
</details>

<details><summary>Q63. What is service account impersonation and why use it?</summary>

A human or pipeline identity acts as a service account via short-lived tokens (`impersonate_service_account` in the provider). Gives audit trails and no downloaded keys.
</details>

<details><summary>Q64. What are provider-defined functions?</summary>

Functions shipped by a provider (Terraform 1.8+) and called as `provider::NAME::function(...)`. Useful for parsing and transforming values specific to that provider. Check the provider's docs for what exists.
</details>

<details><summary>Q65. How do you control provider versions?</summary>

`required_providers` with a constraint like `~> 6.0`, plus the committed lock file. Upgrade deliberately in a PR. (Module 08, 20)
</details>

<details><summary>Q66. What is a provider mirror and why use one?</summary>

A local or internal source for provider binaries (network mirror or filesystem mirror configured in the CLI config). Needed in air-gapped networks and for speed and supply-chain control.
</details>

<details><summary>Q67. How do you avoid secrets in state?</summary>

Do not pass secrets as resource arguments when avoidable. Use ephemeral resources and write-only attributes (Terraform 1.10 and 1.11 and later) where the provider supports them, read secrets at runtime from Secret Manager, and keep the state encrypted and tightly restricted. (Module 09)
</details>

<details><summary>Q68. What are ephemeral resources and write-only attributes?</summary>

Ephemeral resources exist only during a run and are never saved to state or plan. Write-only attributes accept a value without storing it in state. Support depends on the provider and resource, so check the docs.
</details>

<details><summary>Q69. Does `sensitive = true` protect a value?</summary>

It hides it from CLI output and plan display only. The value is still in state and in plan files. Treat state and plan artifacts as secrets.
</details>

<details><summary>Q70. How do you protect plan files in CI?</summary>

They can contain sensitive values. Store them as short-lived restricted artifacts, encrypt if stored, delete after apply, and never attach them to public logs.
</details>

<details><summary>Q71. How is a CMEK-encrypted state bucket different from default encryption?</summary>

Google always encrypts at rest with Google-managed keys. CMEK lets you control the key (rotation, disable, audit). It does not hide state from anyone with bucket read access, so IAM still matters.
</details>

<details><summary>Q72. Why are provisioners a last resort?</summary>

They are imperative, are not part of the plan, cannot be reasoned about by the graph, fail leaving tainted resources, and depend on connectivity. Prefer provider resources, startup scripts, images or config tools. (Module 10)
</details>

<details><summary>Q73. When is `local-exec` acceptable?</summary>

Small glue that has no provider equivalent, made idempotent, with `triggers_replace` on `terraform_data` so it reruns when needed, and with `when = destroy` cleanup where required.
</details>

<details><summary>Q74. What is the `external` data source and its risks?</summary>

It runs a program and reads its JSON output. It runs on every plan, must be fast and deterministic, and needs the tool installed in CI. Use for small lookups only.
</details>

<details><summary>Q75. How do you hand off from Terraform to Helm or kubectl?</summary>

Terraform creates the cluster and outputs identifiers. A second stack with the Kubernetes or Helm provider (or a GitOps tool such as Argo CD or Flux) deploys workloads. Do not create a cluster and configure its provider in the same apply.
</details>

<details><summary>Q76. Why not create the GKE cluster and its Helm releases in one apply?</summary>

The Kubernetes provider needs cluster credentials at plan time, which do not exist before creation. It also couples cluster and app lifecycles and widens blast radius. Use separate stacks. (Module 15)
</details>

---

## 5. GCP architecture

<details><summary>Q77. What does a GCP landing zone contain?</summary>

Organisation, folders, a project factory, org policies, billing setup, IAM groups, log sinks, naming and labels, a seed project with state bucket and runner identity, and shared networking. (Module 11)
</details>

<details><summary>Q78. How do you create projects at scale?</summary>

A project factory module: one input map, one module call per project, standard APIs, labels, budget, service accounts and IAM. Reference the Cloud Foundation Toolkit or fabric modules rather than writing your own from scratch.
</details>

<details><summary>Q79. What do org policies give you that IAM does not?</summary>

Constraints on what can be done regardless of permissions (for example no external IPs on VMs, restrict regions, disable service account key creation). IAM says who may act; org policy says what is allowed at all.
</details>

<details><summary>Q80. Why enable APIs in an earlier stack?</summary>

API enablement is eventually consistent and global to the project; doing it earlier prevents races and keeps `disable_on_destroy` decisions in one place. (Module 11, 21)
</details>

<details><summary>Q81. Shared VPC vs VPC peering?</summary>

Shared VPC has one host project network used by service projects, with central firewall and routing control. Peering connects separate VPCs and is not transitive. Shared VPC suits central network teams; peering suits independent teams and partner connections. (Module 12)
</details>

<details><summary>Q82. What is hub-and-spoke on GCP?</summary>

A central hub network (shared services, egress, inspection) connected to spoke networks via VPC peering, Network Connectivity Center or VPN. Peering is non-transitive, so routing through the hub needs extra design.
</details>

<details><summary>Q83. How do hierarchical firewall policies differ from VPC firewall rules?</summary>

Policies attach at organisation or folder level and are evaluated before VPC rules, so security can enforce rules that project teams cannot override.
</details>

<details><summary>Q84. How do you plan IP ranges?</summary>

Reserve a big supernet, carve it with `cidrsubnet` into per-environment and per-region blocks, and record the allocation in code. Leave room for growth, secondary ranges for GKE pods and services, and avoid overlap with on-premises.
</details>

<details><summary>Q85. What Terraform trap exists with subnets and IP ranges?</summary>

Changing `ip_cidr_range` can force replacement (or expand in place only for growing the range, depending on the case), which breaks everything attached. Plan ranges carefully and review plans for `forces replacement`.
</details>

<details><summary>Q86. Cloud NAT: what and why?</summary>

Managed outbound NAT for VMs without external IPs, attached to a Cloud Router per region. Watch port exhaustion for many VMs sharing few NAT IPs.
</details>

<details><summary>Q87. What is Private Service Connect?</summary>

A way to reach Google APIs or a producer's service through a private endpoint in your VPC, without exposing public IPs or peering whole networks.
</details>

<details><summary>Q88. How do you roll out a new VM template to a MIG with Terraform?</summary>

New instance template with `create_before_destroy` and `name_prefix`, point the MIG `version` at it, and set `update_policy` (rolling, max surge, max unavailable). Canary with a second `version` block and a target size percentage. (Module 13)
</details>

<details><summary>Q89. Startup scripts vs custom images?</summary>

Startup scripts are simple but slow, depend on external downloads at boot and vary run to run. Images are faster and reproducible but need a build pipeline. Mature teams bake images and keep startup scripts tiny.
</details>

<details><summary>Q90. Authoritative vs additive IAM resources?</summary>

`google_*_iam_policy` replaces the entire policy; `_iam_binding` is authoritative for one role; `_iam_member` adds one member. Authoritative resources can delete access made elsewhere, including your own admin access. Prefer `_member` unless you truly own the whole role or policy. (Module 14)
</details>

<details><summary>Q91. What are IAM conditions used for?</summary>

Limit a grant by time, resource name or tags (for example access expires, or only to buckets with a prefix). Conditions complicate import and diffing; test carefully.
</details>

<details><summary>Q92. Custom roles: when and how?</summary>

When predefined roles are too broad. Define the smallest permission list, version them in code, and remember permissions change over time and stage (alpha, beta, GA) matters. Prefer predefined roles when they fit.
</details>

<details><summary>Q93. Bucket design for governance?</summary>

Uniform bucket-level access, public access prevention, retention policies and holds where required, versioning plus lifecycle rules, CMEK if mandated, location chosen on purpose, and labels. Separate buckets by data class and owner.
</details>

<details><summary>Q94. What makes a GKE cluster "production" in Terraform?</summary>

Private nodes, separate node pools (default pool removed), Workload Identity, release channel, maintenance windows and exclusions, network policy or Dataplane V2, control plane authorised networks, and `deletion_protection` and lifecycle rules against recreation. (Module 15)
</details>

<details><summary>Q95. How do you avoid cluster recreation?</summary>

Know which arguments force replacement, `ignore_changes` on fields managed by GKE (such as node counts under autoscaling), manage node pools separately, review plans for `forces replacement`, and set deletion protection.
</details>

<details><summary>Q96. Workload Identity for GKE vs node service accounts?</summary>

Workload Identity maps a Kubernetes service account to a Google service account per workload, so pods get only what they need. Node service accounts give every pod on the node the same rights.
</details>

---

## 6. Testing, policy, CI/CD, operations and upgrades

<details><summary>Q97. What does a test pyramid look like for Terraform?</summary>

Many cheap checks (fmt, validate, lint), plan-mode `terraform test` with mock providers, fewer apply-mode tests in a sandbox, and very few end-to-end tests. Cost and time rise with each level. (Module 16)
</details>

<details><summary>Q98. How do mock providers help in `terraform test`?</summary>

They fake provider responses so tests of logic and validation run in seconds with no cloud access and no cost. They cannot prove that the real API accepts your values.
</details>

<details><summary>Q99. What does `expect_failures` do?</summary>

A test run block that passes only if a named validation, precondition or check fails. It lets you test your guardrails.
</details>

<details><summary>Q100. Terraform test vs Terratest?</summary>

`terraform test` is native HCL, good for module contracts. Terratest is Go code that can call other tools, hit the deployed endpoint and do richer assertions, at higher cost and complexity.
</details>

<details><summary>Q101. How does policy as code work with Terraform?</summary>

Render the plan to JSON and run rules (OPA/Rego with conftest, or Sentinel in HCP Terraform) in CI before apply. Rules look at `resource_changes` and fail the build. Org policies enforce a second layer in the cloud itself. (Module 17)
</details>

<details><summary>Q102. Checkov or trivy vs OPA?</summary>

Checkov and trivy come with many ready-made rules for misconfiguration scanning; OPA is for your own rules, including custom business logic. Many teams use both.
</details>

<details><summary>Q103. How do you control cost in PRs?</summary>

Infracost (or similar) comments the estimated monthly cost delta from the plan, with thresholds that require approval, plus budgets and alerts in the cloud. Estimates are approximations.
</details>

<details><summary>Q104. Describe a safe CI/CD flow.</summary>

PR: fmt, validate, lint, plan to file, policy check, cost, plan comment. Merge: apply the saved plan (or re-plan with check) with an environment approval for prod, one run at a time per stack, WIF auth, and logs retained. (Module 18)
</details>

<details><summary>Q105. Why apply the saved plan rather than a fresh plan?</summary>

Because the saved plan is exactly what was reviewed and policy-checked. A fresh plan can differ if the world changed. If the saved plan is stale, apply fails and you re-review.
</details>

<details><summary>Q106. How do you prevent concurrent runs?</summary>

State locking plus CI concurrency groups (queue, do not cancel an in-progress apply), and per-stack pipelines.
</details>

<details><summary>Q107. Atlantis vs HCP Terraform vs GitHub Actions?</summary>

Atlantis: self-hosted, PR-comment driven, locks per directory. HCP Terraform: managed runs, state, policy, Stacks, with a cost. GitHub Actions: flexible and cheap, but you build locking, plan storage and approvals yourself.
</details>

<details><summary>Q108. How do you handle a 429 error storm?</summary>

Reduce parallelism, split stacks, request quota increases, stagger pipelines, and rely on provider retries. Raising parallelism worsens it. (Module 21)
</details>

<details><summary>Q109. What is a tainted resource?</summary>

A resource whose creation did not finish cleanly (often a failed provisioner). The next apply replaces it. Use `-replace` to force a replacement deliberately and `untaint` if it is fine.
</details>

<details><summary>Q110. How do you upgrade a provider across 80 stacks?</summary>

Read the upgrade guide, fix deprecations, upgrade a canary stack, review plan output, commit lock files, roll out in batches, automate PRs (Renovate), and keep a regular cadence. (Module 20)
</details>

<details><summary>Q111. Terraform vs OpenTofu: how do you choose?</summary>

Terraform uses the BSL licence and has HCP Terraform and Stacks; OpenTofu is MPL-licensed and community-governed, with extras such as state encryption. Compatibility is high but diverging, so test on a copy of state and check each feature you depend on.
</details>

<details><summary>Q112. How do you roll back a bad apply?</summary>

Prefer to fix forward. Otherwise revert code and apply, accepting that data in recreated resources is gone, or restore state and repair reality. Real rollback needs backups and protections (`prevent_destroy`, snapshots) set up beforehand.
</details>

---

## 7. Scenarios

<details><summary>Q113. `terraform plan` shows `1 to destroy, 1 to add` on a production database after a refactor. What do you do?</summary>

Do not apply. Find the `forces replacement` line or the renamed address. If it is an address change, add a `moved` block; if an argument forces it, revert that argument. Confirm the plan shows no destroy, add `prevent_destroy` and `deletion_protection`, and separate refactor from change in future PRs.
</details>

<details><summary>Q114. CI reports "Error acquiring the state lock". What are your steps?</summary>

Read the lock info (who, when, operation). Check whether that run is still alive. If yes, wait or use `-lock-timeout`. If the process is dead, confirm nothing else is applying and run `force-unlock ID`, then plan before apply. Never use `-lock=false`.
</details>

<details><summary>Q115. An apply failed halfway. How do you proceed?</summary>

There is no rollback. Read the error, check for a held lock, plan on the same commit, classify the error (transient, permission, quota, already exists), fix, and re-apply. If the object exists but is not in state, import it.
</details>

<details><summary>Q116. Someone changed a firewall in the console. How do you find and fix it?</summary>

Scheduled `plan -detailed-exitcode` or `-refresh-only` reveals drift. Decide if the console change was right: if yes, update code; if not, apply to revert. Then close the gap: restrict console write access, alert on firewall changes, and add policy.
</details>

<details><summary>Q117. You must split a 3,000-resource state in two without downtime. How?</summary>

Back up the state. In the new stack, add code and `import` blocks. In the old one, delete the code and add `removed` blocks with `destroy = false`. Apply the new stack, then the old. Plan both until clean. Alternatively use `state mv -state-out` with a runbook.
</details>

<details><summary>Q118. A shared module change broke 30 stacks. How do you prevent a repeat?</summary>

Pin consumers to tags, release with semver and a changelog, roll out to canary stacks first, add contract tests for the module, and list consumers in CI for any change to a module.
</details>

<details><summary>Q119. A developer committed a service account key. What is your response?</summary>

Revoke and delete the key immediately, rotate anything it could reach, check audit logs for use, remove it from Git history, add secret scanning to CI, enforce the org policy that blocks key creation, and move CI to WIF.
</details>

<details><summary>Q120. Design Terraform delivery for 40 teams on GCP.</summary>

A platform team owns foundation (org, folders, project factory, network, policies) and golden modules. Layers: foundation, platform, app, with per-stack state, service accounts and CODEOWNERS. A paved-road pipeline template with WIF, plan on PR, policy and cost checks, apply on merge with approvals for prod. Scheduled drift detection. Versioned modules and a quarterly upgrade train. A stack catalogue. Exceptions documented with expiry.
</details>

<details><summary>Q121. Your plan takes 25 minutes. What do you do?</summary>

Measure where time goes (refresh calls, data sources, provisioners). Split the stack by lifecycle and owner. Use `-refresh=false` for PR feedback with a nightly full plan, check quotas before raising parallelism, and remove expensive data sources.
</details>

<details><summary>Q122. A new hire wants to run apply from a laptop to production "just this once". Response?</summary>

Explain why: no audit trail, version drift, and credentials on laptops. Offer a fast path: a PR with a plan, an emergency approval flow, and break-glass access that is logged and time-limited. Fix the pipeline if it is too slow.
</details>

<details><summary>Q123. The cluster and its Helm releases are in one stack and plans keep failing on the provider. How do you fix it?</summary>

Split into a cluster stack and a workloads stack (or a GitOps tool). The workloads stack reads cluster outputs through a data source. Migrate state with `moved`, `removed` and `import`, or with `state mv` between states.
</details>

<details><summary>Q124. You inherit a hand-built GCP environment with no Terraform. Where do you start?</summary>

Inventory with Cloud Asset Inventory, pick a small slice (one project or one service), import with `import` blocks and generated config, clean until the plan is empty, add labels and drift detection, then expand slice by slice. Put guardrails (org policy, CODEOWNERS) in place first so new things are not hand-built.
</details>

---

## 🏗️ Architect's view

How to answer senior questions well:

| Habit | Why it works |
| --- | --- |
| Name 2 or 3 options before choosing | Shows you see trade-offs |
| State what would change your mind | Shows judgement |
| Mention blast radius and rollback | Interviewers worry about safety |
| Mention people and process (owners, approvals) | Architecture is partly organisational |
| Give a small real example | Shows hands-on experience |
| Say "I would check the docs for that argument" | Honesty beats invention |

Common failure modes in interviews:

- Reciting commands without explaining why.
- Proposing the most complex tool first (Terragrunt, Stacks) for a small estate.
- Forgetting state security, locking or recovery.
- Treating `-target`, `-lock=false` or `force-unlock` as everyday tools.
- Ignoring cost and operational burden.

## 🧪 Hands-on

Practise like this, for free:

1. Pick 10 random questions. Answer each out loud in 60 seconds.
2. Open the answer. Note what you missed.
3. For each miss, find the module in brackets and do its hands-on lab (modules 01, 02, 19, 20, 21 and 22 need no cloud account).
4. Ask a friend to read a scenario (Q113 to Q124) and interrupt with "and then?" after each step.
5. Write your own three scenario answers from real incidents you remember.

## 🧹 Clean up

Nothing to clean up. If you ran lab modules, follow the clean-up steps in those modules.

## ⚠️ Common mistakes

1. **Memorising answers** instead of understanding the reason.
2. **Giving only commands** and not the decision behind them.
3. **Overclaiming:** saying "never" or "always" where trade-offs exist.
4. **Skipping scenarios.** Most senior rounds are scenario-based.
5. **Not mentioning safety** (backups, locks, review).
6. **Quoting out-of-date features.** Check current docs for new Terraform and provider features.

## ✅ Check yourself

**Q1.** In one sentence, why is `force-unlock` dangerous?

<details><summary>Answer</summary>
If the lock is real, a second writer can overwrite state and corrupt it.
</details>

**Q2.** What is the safe way to rename a resource?

<details><summary>Answer</summary>
A `moved` block, then confirm the plan shows no destroy or create.
</details>

**Q3.** Why do you prefer `for_each` with stable keys over `count` with lists?

<details><summary>Answer</summary>
Instance identity comes from the key, not the position, so removing one item does not shift and replace the others.
</details>

**Q4.** Where do secrets leak in Terraform even with `sensitive = true`?

<details><summary>Answer</summary>
State files, saved plan files, and sometimes logs. `sensitive` only hides CLI output.
</details>

**Q5 (architect).** Which three things do you put in place first for a new Terraform platform?

<details><summary>Answer</summary>
A protected remote state with versioning and tight IAM; keyless CI (WIF) with plan on PR and approved apply; a layered stack layout with owners and policy checks. Everything else builds on these.
</details>

**Q6 (architect).** How do you decide between building your own modules and using Google's blueprints or fabric modules?

<details><summary>Answer</summary>
Use maintained modules where they fit (less to own, faster security fixes), wrap them in thin internal modules to set defaults and policies, and write your own only for what is unique. Pin versions and review changes like any dependency.
</details>

## 🎤 Interview questions

Use these meta-questions to practise stories, not just facts.

<details><summary>Tell me about the worst Terraform incident you handled.</summary>

Pick a real one. Structure: what happened, how you detected it, what you did first and why, root cause, what you changed afterwards (runbook, guardrail, test).
</details>

<details><summary>How do you introduce Terraform standards in a team that has none?</summary>

Start with a few automatic checks (fmt, validate, labels policy), one golden module and a pipeline template. Make the right way the easy way, document exceptions, and review the standards quarterly.
</details>

<details><summary>How do you explain a risky plan to a non-technical manager?</summary>

State what changes in business terms (downtime, data loss, cost), the likelihood, what protection exists, the rollback, and your recommendation with a clear decision needed.
</details>

<details><summary>What would you not automate with Terraform?</summary>

Things that are inherently imperative or high-churn, such as application deployments and data migrations. Use GitOps or dedicated tools and keep Terraform for infrastructure with a clear desired state.
</details>

## 📚 Official docs

- [Terraform language documentation](https://developer.hashicorp.com/terraform/language)
- [Terraform CLI documentation](https://developer.hashicorp.com/terraform/cli)
- [Terraform tests](https://developer.hashicorp.com/terraform/language/tests)
- [Google provider documentation](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
- [Google Cloud: Terraform best practices](https://cloud.google.com/docs/terraform/best-practices)
- [OpenTofu documentation](https://opentofu.org/docs/)

**Previous:** [23-capstone-enterprise-platform-on-gcp](../23-capstone-enterprise-platform-on-gcp/Readme.md)  |  **Next:** [01-how-terraform-works-internally](../01-how-terraform-works-internally/Readme.md)
