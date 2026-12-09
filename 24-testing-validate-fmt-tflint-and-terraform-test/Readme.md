# Testing Terraform: validate, fmt, tflint, checkov and `terraform test`  🏗️

You can now write a lot of Terraform. This module teaches you how to **check your work before it touches real cloud resources**. Think of it as a spell-checker, a style-checker, a safety-inspector and a set of practice exams, all for your `.tf` files.

## 🧠 The big idea (real-world analogy)

Think of **publishing a book**.

Before the book goes to print, it goes through several checks. Each check is cheap and catches a different kind of mistake.

| Book world | Terraform world |
| --- | --- |
| Spell-check (is every word a real word?) | `terraform validate` (is the syntax and structure valid?) |
| Style guide (same fonts and margins everywhere) | `terraform fmt` (same spacing and layout everywhere) |
| Editor with a checklist of bad habits | `tflint` (finds likely mistakes and bad habits) |
| Security guard reading for secrets | `checkov` / `tfsec` (finds insecure settings) |
| A proof-reader who reads a mock print | `terraform plan` (shows what would change) |
| A quiz that checks the book's facts | `terraform test` (your own automatic checks) |

> ⚠️ **Where the analogy breaks:** a book proof-reader can read the real page. Terraform checks like `validate` never contact the cloud, so they cannot know if a bucket name is already taken. Only `plan` and `apply` talk to the real provider.

## 🤔 Why do we need this?

Without checks:

- A typo in a variable name is found only when you run `apply`, and the apply stops half way.
- Every person formats code differently, so pull requests are full of noisy whitespace changes.
- Someone opens a firewall to the whole internet (`0.0.0.0/0`) and nobody notices in review.
- You change a module and silently break something that used to work.

Cheap checks catch these in seconds, on your laptop or in CI, long before anything is created.

## ⚡ In one minute

- `terraform fmt` rewrites your files into the standard style. Run it always.
- `terraform validate` checks syntax and references. It needs `init` first but no cloud login.
- `tflint` is a separate tool that finds provider-specific mistakes (for example a machine type that does not exist).
- `checkov` and `tfsec` scan for insecure settings (open firewalls, public buckets, missing encryption).
- `terraform test` runs `.tftest.hcl` files: your own assertions, with `command = plan` (safe, creates nothing) or `command = apply` (creates, then destroys).
- Put all of these in CI (module 25) so every pull request gets them for free.

## 🧱 What you will build

A tiny local-only config (no cloud, no cost) with:

- a **validated variable** (rejects bad input),
- a **local file resource**,
- a **test file** with 5 checks that all run with `command = plan`.

```
24-testing-validate-fmt-tflint-and-terraform-test/
├── versions.tf        provider pin (hashicorp/local ~> 2.5)
├── variables.tf       two variables, each with a validation rule
├── main.tf            a local computed name + a local_file
├── outputs.tf         exposes the computed name
├── .gitignore
└── tests/
    └── main.tftest.hcl   5 test runs, all command = plan
```

**Time: 30 min | Cost: free (no cloud used)**

## 📖 Words you'll see

- **Static check**: a check that only reads your code and never creates anything.
- **Linter**: a tool that reads code and points out likely mistakes (`tflint` is one).
- **Policy scan**: a tool that compares your code to security rules (`checkov`, `tfsec`).
- **Assertion**: a statement that must be true, for example "the name equals shop-prod".
- **Test run**: one `run` block inside a `.tftest.hcl` file.
- **`expect_failures`**: tells a test "I expect this validation to fail, and that is a pass".

## 🛠️ Before you start

- Terraform 1.6 or newer (`terraform version`). The `terraform test` command arrived in 1.6.
- Optional, to try the extra tools: `brew install tflint` and `brew install checkov`.
- No Google Cloud needed for this module. Cost: **free**.

## 🔤 Check 1: `terraform fmt`

```bash
terraform fmt            # rewrite files in the current folder
terraform fmt -recursive # also go into sub folders
terraform fmt -check     # do not change anything, exit with an error if a file is not formatted
terraform fmt -diff      # show what would change
```

What each one does:

- `terraform fmt` fixes indentation, aligns the `=` signs and orders spacing. It never changes meaning.
- `-check` is the one you use in CI. It fails the build when someone forgot to run `fmt`.

## ✅ Check 2: `terraform validate`

```bash
terraform init -backend=false   # download providers, skip remote state
terraform validate
```

What it checks:

- Is the HCL syntax right (matching braces, quotes)?
- Do references point at things that exist (`var.nmae` is caught)?
- Are required arguments present, and are types right?

What it does **not** check: whether values make sense in the cloud (a bad region name passes `validate`).

`-backend=false` means "do not connect to my remote state". That makes it safe and fast in CI.

## 🔎 Check 3: `tflint`

`tflint` knows about providers. It can say "this machine type does not exist" long before `apply`.

```bash
tflint --init     # download the rules for your providers
tflint            # run it
```

Optional config file `.tflint.hcl`:

```hcl
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "google" {
  enabled = true
  version = "0.30.0"
  source  = "github.com/terraform-linters/tflint-ruleset-google"
}
```

- The `terraform` plugin catches generic habits: unused variables, missing `description`, missing version pins.
- The `google` plugin catches Google-specific mistakes.
- Check the plugin's page for the newest version number before copying the one above.

## 🛡️ Check 4: `checkov` (or `tfsec` / `trivy`)

These tools read your `.tf` files and compare them to a list of security rules.

```bash
checkov -d .          # scan the current folder
```

Typical findings: a firewall open to `0.0.0.0/0` on port 22, a bucket without uniform access, a VM with a public IP you did not need.

How to treat findings:

- Fix them when you can.
- If one is truly fine, skip it **on purpose and with a comment**, for example `#checkov:skip=CKV_GCP_26:flow logs not needed in sandbox`.
- Never switch the whole tool off to make the build green.

## 🧪 Check 5: `terraform test`

This is Terraform's built-in test runner. You write a file ending in `.tftest.hcl` and Terraform runs it.

The file in this module, `tests/main.tftest.hcl`, has this shape:

```hcl
variables {
  app_name = "shop"
}

run "name_is_app_dash_environment" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = output.resource_name == "shop-prod"
    error_message = "Expected the name to be shop-prod."
  }
}
```

Line by line:

- `variables { ... }` at the top sets inputs used by every run.
- `run "name"` is one test. The name is shown in the results.
- `command = plan` means Terraform only **plans**. Nothing is created. This is fast and free. The other choice, `command = apply`, really creates the resources and then destroys them at the end.
- The inner `variables` block overrides inputs for this one run.
- `assert` holds a `condition` that must be true, and an `error_message` shown if it is false.

Testing that bad input is rejected:

```hcl
run "rejects_bad_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [
    var.environment,
  ]
}
```

- `expect_failures` says "this validation should fail". If it fails, the test **passes**. If it does not fail, the test fails. That proves your guard rail works.

> 💡 "Mock-free" means these tests use the real `local` provider and need no fake provider. For cloud resources there is also a `mock_provider` feature (Terraform 1.7+) that lets you test without credentials. You do not need it here.

Where tests live: files named `*.tftest.hcl` in the module folder or in a `tests/` folder. `terraform test` finds both.

## 🧪 Hands-on

1. Go to the folder.

   ```bash
   cd terraform-tutorial/24-testing-validate-fmt-tflint-and-terraform-test
   ```

2. Download the provider (no cloud, no state backend).

   ```bash
   terraform init -backend=false
   ```

   ✅ You should see: `Terraform has been successfully initialized!`

3. Format and validate.

   ```bash
   terraform fmt -check -recursive
   terraform validate
   ```

   ✅ You should see: no output from `fmt -check`, and `Success! The configuration is valid.`

4. Run the tests.

   ```bash
   terraform test
   ```

   ✅ You should see 5 lines with `pass`, then `Success! 5 passed, 0 failed.`

   **What just happened?** Terraform loaded the config once per `run` block, applied the test's variables, made a **plan** (never an apply), and checked each `assert`. The two `expect_failures` runs passed because the validation rules rejected `qa` and `Shop`. No file was created. Check: `ls out` says "No such file".

5. Break something on purpose. Open `main.tf` and change `${var.environment}` in `locals` to `${var.environmnt}`. Then:

   ```bash
   terraform validate
   ```

   ✅ You should see an error like `Reference to undeclared input variable`. Undo your change.

6. Make a test fail on purpose. In `tests/main.tftest.hcl` change `"shop-prod"` to `"shop-production"` and run `terraform test`.

   ✅ You should see `fail` and your `error_message`. Undo your change.

7. (Optional) If you installed the extra tools:

   ```bash
   tflint --init && tflint
   checkov -d .
   ```

   ✅ You should see a short list of findings or a clean result.

## 🧹 Clean up

Nothing was created, so there is nothing to destroy. Remove the downloaded files:

```bash
rm -rf .terraform .terraform.lock.hcl out
```

## ⚠️ Common mistakes

- **Running `validate` before `init`.** It fails with "Missing required provider". Run `init -backend=false` first.
- **Thinking `validate` proves it will work.** It only proves the code is well formed. Use `plan` for the real check.
- **Using `command = apply` in tests by accident.** It creates real resources and can cost money. Use `plan` unless you really need `apply`.
- **Forgetting `-check` in CI.** Without it `fmt` rewrites files in the CI machine and nothing fails.
- **Silencing security findings with no comment.** Future you will not know why.
- **Committing `.terraform/` and `.terraform.lock.hcl` of throw-away folders.** Keep the lock file for real projects (it pins provider versions) but ignore `.terraform/` always.

## ✅ Check yourself

1. What is the difference between `terraform fmt` and `terraform validate`?
2. Which `fmt` flag is meant for CI?
3. Does `terraform validate` contact the cloud?
4. What does `command = plan` mean in a test `run` block?
5. What does `expect_failures` do?
6. Name two tools that scan Terraform for security problems.

<details>
<summary>Answers</summary>

1. `fmt` fixes the **style** (spacing, alignment). `validate` checks that the code is **correct** (syntax, references, types).
2. `terraform fmt -check`. It fails when files are not formatted and changes nothing.
3. No. It only reads your files and the provider's schema. That is why it is fast.
4. The test only makes a plan and checks it. Nothing is created.
5. It says "this validation or check should fail". The run passes only if it does fail. It proves your guard rails work.
6. `checkov`, `tfsec`, `trivy` (any two).

</details>

## 📚 Official docs

- [terraform fmt](https://developer.hashicorp.com/terraform/cli/commands/fmt)
- [terraform validate](https://developer.hashicorp.com/terraform/cli/commands/validate)
- [terraform test command](https://developer.hashicorp.com/terraform/cli/commands/test)
- [Write Terraform tests](https://developer.hashicorp.com/terraform/language/tests)
- [Custom conditions and variable validation](https://developer.hashicorp.com/terraform/language/expressions/custom-conditions)

**Next:** [25 – CI/CD with GitHub Actions](../25-ci-cd-with-github-actions/Readme.md)

