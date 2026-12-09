# Terraform Tutorial 🏗️

Learn Terraform from zero, using small real-world analogies and hands-on steps you can run yourself. Start free and local (no cloud needed), then move to Google Cloud (GCP) when you are comfortable.

## 🧭 How to use this repo

1. Go in order. Each module builds on the one before it.
2. Every module has a `Readme.md` (the lesson) and real `.tf` files (the code).
3. Type the commands yourself. Reading is not the same as doing.
4. Always run the **Clean up** step so nothing keeps costing money.

## 🗺️ Learning path

```
Basics (free, local)  →  Language  →  State & teamwork  →  GCP  →  Pro skills  →  Capstone
   01 – 04                05 – 10        11 – 18            19 – 23    24 – 26         27
```

## ✅ Checklist

### Part 1 – Basics (local, free)
- [ ] [01 – What is Terraform and IaC](01-what-is-terraform-and-iac/Readme.md)
- [ ] [02 – Install and first config](02-install-and-first-config/Readme.md)
- [ ] [03 – Core workflow: init, plan, apply, destroy](03-core-workflow-init-plan-apply-destroy/Readme.md)
- [ ] [04 – Providers and resources](04-providers-and-resources/Readme.md)

### Part 2 – The language
- [ ] [05 – Variables and tfvars](05-variables-and-tfvars/Readme.md)
- [ ] [06 – Outputs and locals](06-outputs-and-locals/Readme.md)
- [ ] [07 – Data sources](07-data-sources/Readme.md)
- [ ] [08 – Expressions, conditionals and for](08-expressions-conditionals-and-for/Readme.md)
- [ ] [09 – count, for_each and dynamic blocks](09-count-for-each-and-dynamic-blocks/Readme.md)
- [ ] [10 – Dependencies and lifecycle](10-dependencies-and-lifecycle/Readme.md)

### Part 3 – State, modules and teamwork
- [ ] [11 – State explained](11-state-explained/Readme.md)
- [ ] [12 – State commands, import and moved](12-state-commands-import-and-moved/Readme.md)
- [ ] [13 – Modules](13-modules/Readme.md)
- [ ] [14 – Remote state on GCS and locking](14-remote-state-gcs-and-locking/Readme.md)
- [ ] [15 – Workspaces and environments](15-workspaces-and-environments/Readme.md)
- [ ] [16 – Built-in functions](16-built-in-functions/Readme.md)
- [ ] [17 – Provisioners and terraform_data](17-provisioners-and-terraform-data/Readme.md)
- [ ] [18 – Secrets and sensitive values](18-secrets-and-sensitive-values/Readme.md)

### Part 4 – Terraform on GCP
- [ ] [19 – GCP getting started: auth and project](19-gcp-getting-started-auth-and-project/Readme.md)
- [ ] [20 – VPC, subnets and firewall](20-gcp-vpc-subnets-firewall/Readme.md)
- [ ] [21 – Compute Engine instance](21-gcp-compute-instance/Readme.md)
- [ ] [22 – Storage bucket and IAM](22-gcp-storage-bucket-and-iam/Readme.md)
- [ ] [23 – GKE cluster](23-gcp-gke-cluster/Readme.md)

### Part 5 – Professional skills
- [ ] [24 – Testing: validate, fmt, tflint and terraform test](24-testing-validate-fmt-tflint-and-terraform-test/Readme.md)
- [ ] [25 – CI/CD with GitHub Actions](25-ci-cd-with-github-actions/Readme.md)
- [ ] [26 – Best practices and project structure](26-best-practices-and-project-structure/Readme.md)

### Part 6 – Put it together
- [ ] [27 – Capstone: three-tier app on GCP](27-capstone-three-tier-on-gcp/Readme.md)
- [ ] [28 – Interview questions](28-terraform-interview-questions/Readme.md)

## 🧰 What you need

| Tool | Used for |
|---|---|
| Terraform 1.9 or newer | Everything |
| A text editor (VS Code etc.) | Writing `.tf` files |
| A GCP project (a sandbox is ideal) | Modules 14 and 19–27 |
| `gcloud` CLI | GCP login |

Modules 01–13 and 15–18 need **no cloud account at all**.

## 💸 Cost safety

- Modules 01–18 are free.
- GCP modules say clearly if something costs money. Always run `terraform destroy` when you finish.
- Set a budget alert on your GCP project before starting module 19.

## 🔗 Related

The companion [Kubernetes Tutorial](../kubernetes-tutorial) covers what runs *on* the infrastructure you build here, including GKE.

## 📝 A note on OpenTofu

OpenTofu is a community fork of Terraform. Almost everything here works with it too: replace the word `terraform` with `tofu` in commands.
