# CI/CD for Terraform with GitHub Actions  🏗️

Until now you ran `terraform apply` from your laptop. That works for learning, but teams do not do it that way. In this module a **robot in GitHub** checks every change, shows the plan to reviewers, and applies only after the change is merged. The robot logs in to Google Cloud **without any stored password or key file**.

## 🧠 The big idea (real-world analogy)

Think of **a building with a security desk and a visitor badge system**.

- Instead of giving the cleaner a permanent master key (a JSON key file), the desk checks who they are every day and hands out a **badge that expires in an hour**.
- Before anyone renovates, an inspector reads the plan and signs it. Only then does the work start.

| Building world | Terraform CI/CD world |
| --- | --- |
| Renovation plan pinned to the notice board | `terraform plan` posted as a pull request comment |
| Inspector signs off | Reviewer approves the pull request |
| Work starts only after sign-off | `apply` runs only after merge to `main` |
| Master key kept by the cleaner | A stored service-account key (**avoid this**) |
| Daily badge that expires in an hour | Workload Identity Federation (short-lived token) |
| Security desk that trusts only your company's ID | Pool + provider that accepts only your GitHub repo |

> ⚠️ **Where the analogy breaks:** a real security desk can see a person's face. GitHub and Google only see a **signed token** (a digital note). If you configure the trust rule too loosely (for example "any GitHub repo"), strangers can get badges. Always restrict to your own repository.

## 🤔 Why do we need this?

Without CI/CD:

- "It works on my laptop" but another person's laptop has a different Terraform version.
- Nobody reviews the plan. Someone applies a destroy by accident.
- Two people apply at the same time and fight over the state.
- A service-account key file is created, copied into chat, and lives forever. It will leak one day.

With CI/CD every change is checked the same way, reviewed, and applied by one trusted place.

## ⚡ In one minute

- Two workflow files: one runs on **pull requests** (fmt, validate, test, plan), one runs on **push to main** (apply).
- The plan is posted on the pull request so humans review the real effect.
- GitHub proves its identity to Google with **OIDC** (a short-lived signed token). Google trusts it through **Workload Identity Federation (WIF)**.
- **No JSON key** is stored in GitHub secrets. Only non-secret ids are stored (as repository *variables*).
- The apply job uses a GitHub **environment** that can require a person to click "Approve".
- `concurrency` makes sure only one apply runs at a time.

## 🧱 What you will build

```
 Pull request ──► [fmt] ► [validate] ► [test] ► [plan] ──► comment on PR
                                                                │ review + merge
                                                                ▼
 Push to main ───────────────────────────► [approve?] ► [apply]
                                                │
                   GitHub token (OIDC) ─────────┘ "I am repo owner/name"
                          │
                          ▼
           Google: Workload Identity Pool ─► impersonates Service Account ─► GCP project
```

Files in this folder:

```
25-ci-cd-with-github-actions/
├── versions.tf  variables.tf  outputs.tf    provider + inputs + outputs
├── wif.tf                                   one-time WIF setup (pool, provider, service account)
├── terraform.tfvars.example                 sample inputs (copy and fill in)
└── github-example/workflows/
    ├── terraform-pr.yml                     copy to .github/workflows/ in your repo
    └── terraform-apply.yml                  copy to .github/workflows/ in your repo
```

> The workflow examples live in `github-example/` (not `.github/`) so they do **not** run from this tutorial folder. You copy them into the root of your own repository.

**Time: 45 min | Cost: very small (free IAM objects; no compute is created)**

## 📖 Words you'll see

- **CI (continuous integration)**: automatic checks on every change.
- **CD (continuous delivery/deployment)**: automatically applying a change after it passes.
- **Workflow**: a YAML file in `.github/workflows/` describing what GitHub should run.
- **Job / step**: a job is a group of steps that run on one machine. A step is one command or action.
- **OIDC**: OpenID Connect. A standard way to prove identity with a signed token.
- **Workload Identity Federation (WIF)**: Google's feature that trusts outside identities (like GitHub) instead of keys.
- **Service account**: a robot user in GCP that holds permissions.
- **Impersonate**: act as the service account for a short time.
- **Environment (GitHub)**: a named place such as `production` where you can add approval rules.

## 🛠️ Before you start

- A GitHub repository you own (a private practice repo is perfect).
- A GCP sandbox project, `gcloud auth application-default login` done (module 19), and the IAM, IAM Credentials and Security Token Service APIs enabled:

  ```bash
  gcloud services enable iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com cloudresourcemanager.googleapis.com --project YOUR_PROJECT_ID
  ```

- Cost: **small**. A pool, provider and service account are free. The CI itself costs nothing on GitHub for a small practice repo.
- Destroy `wif.tf` resources when you finish.

## 🔑 Concept 1: why not a stored key?

A service-account JSON key is a password in a file. Problems:

- It does not expire by itself.
- It gets copied, committed and leaked.
- Rotating it is manual work.

Workload Identity Federation removes the file completely. Every run gets a fresh token that lasts about an hour.

## 🧩 Concept 2: the one-time setup (`wif.tf`)

```hcl
resource "google_service_account" "ci" {
  account_id   = "github-terraform-ci"
  display_name = "Terraform runs from GitHub Actions"
}
```

- Creates the robot user the pipeline will act as.

```hcl
resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github-pool"
  display_name              = "GitHub Actions pool"
}
```

- A **pool** is a container for outside identities.

```hcl
resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }

  attribute_condition = "assertion.repository == \"${var.github_repo}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}
```

- The **provider** says "I trust tokens signed by GitHub".
- `attribute_mapping` copies facts from the token (like the repository name) so we can use them in rules.
- `attribute_condition` is the safety lock. Tokens from any other repository are rejected right away. Never skip it.

```hcl
resource "google_service_account_iam_member" "github_can_impersonate" {
  service_account_id = google_service_account.ci.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repo}"
}
```

- Lets identities from your repo act as the service account.

```hcl
resource "google_project_iam_member" "ci_editor" {
  project = var.project_id
  role    = "roles/editor"
  member  = "serviceAccount:${google_service_account.ci.email}"
}
```

- Gives the service account power over the project. `roles/editor` is broad. It is fine for a sandbox. In real life give only the roles your Terraform needs.

## 🔁 Concept 3: the pull request workflow

Key parts of `terraform-pr.yml`:

```yaml
on:
  pull_request:
    paths:
      - "infra/**"
```

- Run only when files under `infra/` change.

```yaml
permissions:
  contents: read
  id-token: write
  pull-requests: write
```

- `id-token: write` lets the job request the OIDC token. Without it, login fails.
- Everything else is kept to the minimum.

```yaml
      - name: Format check
        run: terraform fmt -check -recursive
      - name: Validate
        run: terraform validate
      - name: Run tests
        run: terraform test
```

- The cheap checks from module 24 run first, with no cloud login.

```yaml
      - id: auth
        uses: google-github-actions/auth@v2
        with:
          workload_identity_provider: ${{ vars.GCP_WIF_PROVIDER }}
          service_account: ${{ vars.GCP_SERVICE_ACCOUNT }}
```

- Logs in to Google using the token. Note `vars.`, not `secrets.`. These ids are not secret.

```yaml
      - name: Plan
        run: terraform plan -no-color -input=false -out=tfplan | tee plan.txt
```

- `-input=false` means "never wait for a question". `-no-color` keeps the log readable. The plan is saved to a file and then posted as a comment by the last step.

## 🚀 Concept 4: the apply workflow

```yaml
on:
  push:
    branches: [main]
```

- Runs only after a merge.

```yaml
concurrency:
  group: terraform-apply
  cancel-in-progress: false
```

- One apply at a time. A second one waits instead of cancelling the first.

```yaml
    environment: production
```

- Ties the job to the `production` environment. In GitHub: **Settings > Environments > production > Required reviewers**. The job pauses until a person approves.

```yaml
      - run: terraform plan -out=tfplan
      - run: terraform apply -input=false tfplan
```

- Applies the saved plan file.

> 💡 For the strongest guarantee, save the plan in the pull request job and apply that exact file later. The simple version here re-plans on `main`, which is fine for learning.

Remote state matters here. CI machines are thrown away after each run, so state **must** live in a remote backend (module 14), not on the runner.

## 🧪 Hands-on

Use a practice repo. Replace the placeholders with your own values.

1. Create the one-time WIF setup from your laptop.

   ```bash
   cd terraform-tutorial/25-ci-cd-with-github-actions
   cp terraform.tfvars.example terraform.tfvars
   ```

   Edit the new file: set `project_id` to your sandbox project and `github_repo` to `owner/name` of your practice repo.

   ✅ You should see: the file has two lines with your values.

2. Initialise and plan.

   ```bash
   terraform init
   terraform plan
   ```

   ✅ You should see: `Plan: 5 to add, 0 to change, 0 to destroy.`

3. Create the resources.

   ```bash
   terraform apply
   ```

   Type `yes` when asked.

   ✅ You should see: `Apply complete! Resources: 5 added` and two outputs, `service_account_email` and `workload_identity_provider`.

   **What just happened?** You made a pool that trusts GitHub, a provider that only accepts your repository, and a robot service account your repo is allowed to borrow.

4. In your GitHub repo, go to **Settings > Secrets and variables > Actions > Variables** and add three **variables** (not secrets):

   - `GCP_PROJECT_ID`: your project id
   - `GCP_WIF_PROVIDER`: the `workload_identity_provider` output
   - `GCP_SERVICE_ACCOUNT`: the `service_account_email` output

   ✅ You should see: three variables listed.

5. In your repo, create a folder `infra/` with a tiny config (for example a single `google_storage_bucket` using `var.project_id`, plus a `backend "gcs"` block from module 14). Copy the two workflow files:

   ```bash
   mkdir -p .github/workflows
   cp path/to/25-ci-cd-with-github-actions/github-example/workflows/*.yml .github/workflows/
   ```

6. Create the GitHub environment named `production` and add yourself as a required reviewer.

7. Push a branch, open a pull request.

   ✅ You should see: the `terraform-pr` check runs, goes green, and a **Terraform plan** comment appears on the pull request.

8. Merge the pull request.

   ✅ You should see: the `terraform-apply` run waits for your approval. After you approve it, it applies and the resource appears in GCP.

   **What just happened?** GitHub asked for a token, Google checked it came from your repository, handed out a short-lived badge for the service account, and Terraform used it. No key file existed at any point.

## 🧹 Clean up

1. Delete anything the pipeline created (remove it from `infra/`, merge, let the pipeline apply the delete, or run a destroy yourself).
2. Remove the WIF setup:

   ```bash
   cd terraform-tutorial/25-ci-cd-with-github-actions
   terraform destroy
   ```

3. Delete the three GitHub variables and the `production` environment if you no longer need them.

## ⚠️ Common mistakes

- **Missing `id-token: write`.** Login fails with "unable to get OIDC token".
- **No `attribute_condition`.** Anyone on GitHub could try to use your pool. Always restrict to your repo.
- **Wrong `github_repo` format.** It must be `owner/name`, exactly as GitHub shows it (case matters).
- **Storing a JSON key in secrets "just for now".** It never gets removed. Use WIF.
- **Local state in CI.** The runner is deleted, the state is lost. Use a remote backend.
- **Auto-applying with no review.** Keep an approval on the `production` environment.
- **Giving `roles/owner` to the pipeline.** Use the smallest roles that work.
- **Forgetting to enable the APIs** (`iamcredentials`, `sts`). Login fails with a permission error.

## ✅ Check yourself

1. Why is a stored service-account key risky?
2. What does `id-token: write` allow?
3. What does `attribute_condition` protect against?
4. When does the apply workflow run, and what can pause it?
5. Why must CI use remote state?
6. Why are the WIF ids stored as variables and not secrets?

<details>
<summary>Answers</summary>

1. It is a long-lived password in a file. It can be copied or leaked and it does not expire on its own.
2. It lets the job ask GitHub for a short-lived OIDC token to prove its identity to Google.
3. It makes the provider accept tokens only from your repository, so other GitHub users cannot use your pool.
4. After a push (merge) to `main`. A required reviewer on the `production` environment can pause it until approved.
5. The runner is destroyed after each run, so local state would be lost. Remote state is shared and locked.
6. They are only names and addresses, not passwords. The trust rule, not secrecy, is what keeps things safe.

</details>

## 📚 Official docs

- [Automate Terraform with GitHub Actions](https://developer.hashicorp.com/terraform/tutorials/automation/github-actions)
- [Running Terraform in automation](https://developer.hashicorp.com/terraform/tutorials/automation/automate-terraform)
- [google_iam_workload_identity_pool_provider](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/iam_workload_identity_pool_provider)
- [google_service_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/google_service_account)

**Next:** [26 – Best practices and project structure](../26-best-practices-and-project-structure/Readme.md)
