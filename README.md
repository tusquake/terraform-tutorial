# Terraform: Intermediate to Architect 🏗️

You can already write Terraform that works. This track teaches what comes next: how Terraform really works inside, how to manage state and teams safely, how to design modules and environments, how to run it on Google Cloud (GCP) at scale, and how to test, secure, automate and operate it like an architect.

Every topic is written for a junior to follow: an everyday analogy first, short sentences, small examples before big ones.

## ✅ What you should already know

This track does **not** re-teach these:

- `init`, `plan`, `apply`, `destroy`
- Providers, resources, variables, outputs, locals
- Data sources
- Basic `count`, `for_each` and expressions
- Writing and calling a simple module

If any of that feels shaky, skim the [official tutorials](https://developer.hashicorp.com/terraform/tutorials) first.

## 🗺️ Learning path

```
Inside Terraform → State & environments → Language at depth → Providers & secrets → GCP at scale
     01               02 – 04                 05 – 07             08 – 10              11 – 15

→ Quality & delivery → Operating at scale → Design & capstone → Interview
      16 – 18               19 – 21              22 – 23            24
```

## 📚 Checklist

### 🔍 Inside Terraform, state and environments
- [ ] [01 – How Terraform works internally](01-how-terraform-works-internally/Readme.md): graph, plugins, plan engine
- [ ] [02 – Advanced state management](02-advanced-state-management/Readme.md): state commands, import, moved and removed blocks, recovery
- [ ] [03 – Remote state, backends and locking](03-remote-state-backends-and-locking/Readme.md)
- [ ] [04 – Environment strategies: workspaces vs layouts](04-environment-strategies-workspaces-and-layouts/Readme.md)

### 🧩 The language at depth
- [ ] [05 – Advanced module design](05-advanced-module-design/Readme.md)
- [ ] [06 – Complex types, for_each and dynamic blocks](06-complex-types-for-each-and-dynamic-blocks/Readme.md)
- [ ] [07 – Lifecycle, dependencies and safe changes](07-lifecycle-dependencies-and-safe-changes/Readme.md)

### 🔌 Providers, secrets and integration
- [ ] [08 – Advanced providers: aliases and auth](08-advanced-providers-aliases-and-auth/Readme.md)
- [ ] [09 – Secrets, ephemeral values and state security](09-secrets-ephemeral-values-and-state-security/Readme.md)
- [ ] [10 – Provisioners and integrating other tools](10-provisioners-and-integrating-other-tools/Readme.md)

### ☁️ Terraform on GCP at scale
- [ ] [11 – GCP landing zone](11-gcp-landing-zone-with-terraform/Readme.md)
- [ ] [12 – Networking at scale](12-gcp-networking-at-scale/Readme.md)
- [ ] [13 – Compute patterns: MIGs and rollouts](13-gcp-compute-patterns-mig-and-rollouts/Readme.md)
- [ ] [14 – IAM and storage governance](14-gcp-iam-and-storage-governance/Readme.md)
- [ ] [15 – Production GKE](15-gke-production-with-terraform/Readme.md)

### 🛡️ Quality and delivery
- [ ] [16 – Testing Terraform](16-testing-terraform/Readme.md)
- [ ] [17 – Policy as code and cost guardrails](17-policy-as-code-and-cost-guardrails/Readme.md)
- [ ] [18 – CI/CD and drift detection](18-cicd-and-drift-detection/Readme.md)

### 🏛️ Operating at scale and architecture
- [ ] [19 – Scaling Terraform to large codebases](19-scaling-terraform-large-codebases/Readme.md)
- [ ] [20 – Refactoring and upgrading safely](20-refactoring-and-upgrading-safely/Readme.md)
- [ ] [21 – Operations, debugging and recovery](21-operations-debugging-and-recovery/Readme.md)
- [ ] [22 – Best practices and architecture patterns](22-best-practices-and-architecture-patterns/Readme.md)
- [ ] [23 – Capstone: enterprise platform on GCP](23-capstone-enterprise-platform-on-gcp/Readme.md)

### 🎤 Interview
- [ ] [24 – Advanced interview questions](24-advanced-interview-questions/Readme.md)

## 🧰 What you need

| Tool | Used for |
|---|---|
| Terraform 1.9 or newer | Everything |
| A GCP project (a sandbox is ideal) and `gcloud` | Topics 03, 11–15, 17–18, 23 |
| Optional: `tflint`, `checkov`, `conftest`, `infracost` | Topics 16–17 |

Topics 01, 02, 04–10, 16, 19–22 run locally with free providers.

## 💸 Cost safety

- Local topics cost nothing.
- GCP topics say clearly where money is involved and end with a destroy step. Set a budget alert before topic 11.

## 🔗 Related

- [Kubernetes Tutorial](../kubernetes-tutorial) covers what runs on the infrastructure you build.
- [Ansible Tutorial](../ansible-tutorial) configures servers after Terraform creates them.

## 📝 OpenTofu

Most topics work with OpenTofu too (replace `terraform` with `tofu`). Where behaviour differs, the topic says so.
