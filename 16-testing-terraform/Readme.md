# Testing Terraform  🏗️

> Catch mistakes before they reach the cloud: cheap checks on every commit, fast plan-mode tests with mock providers, and a few real apply-mode tests where they matter.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (local provider and mock providers only)

## 🧠 The big idea (real-world analogy)

Think of **building a bridge**.

- First, an engineer checks the **blueprint for typos** (format, validate).
- Then a **checklist inspector** looks for known bad habits (lint, security scan).
- Then the team runs a **computer simulation** of the bridge (a plan-mode test with a mock provider). It is fast and free.
- Finally, a **small real model** is built and loaded with weights (an apply-mode test). It is slow and costs money, so you do it only for the parts that matter.

| Real world | Terraform |
|---|---|
| Typos in the blueprint | `terraform fmt`, `terraform validate` |
| Checklist inspector | `tflint`, `checkov` or `trivy config` |
| Computer simulation | `terraform test` with `command = plan` and mock providers |
| Small real model | `terraform test` with `command = apply`, or Terratest |
| Tests of the rules themselves | Contract tests on module inputs and outputs |

> ⚠️ **Where the analogy breaks:** a bridge simulation uses physics that match reality. A mock provider only returns **fake values**, so it cannot tell you if the real cloud will accept your request. That is the job of a real apply, once in a while.

## 🤔 Why does this matter at scale?

- A module used by 40 teams gets a "small" change. Nobody notices it removed an output. 40 stacks break on Monday.
- A default flips from `true` to `false` and 12 buckets lose versioning.
- A reviewer reads a 900-line plan, gets tired, and misses the one `must be replaced`.
- Integration tests create real cloud resources, run for 25 minutes, fail halfway, and leave orphans that cost money for months.
- A team stops writing tests because "they are slow and flaky".

Good testing is a **pyramid**: many cheap tests at the bottom, few expensive ones at the top.

## ⚡ In one minute

- **`terraform fmt` and `validate`** are free and instant. Run them always.
- **Linters and scanners** (`tflint`, `checkov`, `trivy`) find bad patterns and risky settings without any cloud access.
- **`terraform test`** runs `.tftest.hcl` files. Each `run` block does a plan or an apply and checks **assertions**.
- **`mock_provider`** replaces a real provider with a fake one. No credentials, no network, no cost.
- **`expect_failures`** proves your guard rails (validations, preconditions, checks) really fire.
- **Terratest** (Go) is for end-to-end tests that call real endpoints.
- Put each kind of test at the right level, and run the slow ones less often.

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Unit test** | Tests one module or config alone, usually with no real cloud. |
| **Integration test** | Creates real resources and checks they work. |
| **Contract test** | Checks a module's public promise: inputs it accepts, outputs it returns, safe defaults. |
| **Run block** | One step in a test file. It has a command, variables and assertions. |
| **Assertion** | A condition that must be true. |
| **Mock provider** | A fake provider that makes up values for computed fields. |
| **Override** | A way to set exact fake values for a resource, data source or module in a test. |
| **Linter** | A tool that reads code for mistakes and style issues. |
| **Policy scan** | A tool that reads code or plans for insecure settings. |
| **Flaky test** | A test that sometimes passes and sometimes fails for no code reason. |

## 🛠️ Before you start

This module **assumes you already know**:

- Terraform basics, `variable` validation blocks, `lifecycle` preconditions and postconditions, and `check` blocks (module 07 and module 05).
- How to read a plan.
- Basic module structure.

You need Terraform `>= 1.9`. Optional: `tflint` and `checkov` (or `trivy`) installed, if you want to try the scanners. Everything required runs with plain Terraform.

💰 **Cost:** free. The root example uses the `local` provider. The module example uses a **mock** Google provider, so no credentials and no cloud calls.

Folder map:

```text
16-testing-terraform/
  main.tf variables.tf outputs.tf versions.tf   <- a tiny config with a precondition and a check
  tests/unit.tftest.hcl                          <- plan-mode tests
  tests/apply.tftest.hcl                         <- apply-mode test (local files)
  modules/bucket/                                <- a small module for GCP
    tests/bucket.tftest.hcl                      <- mock provider tests
  .tflint.hcl                                    <- linter config
```

## 1. The pyramid and the order of checks

```text
              /\
             /  \     few    real apply, end to end (Terratest, apply-mode)    minutes, costs money
            /----\
           /      \   some   plan-mode tests with mock providers                seconds, free
          /--------\
         /          \ many   fmt, validate, tflint, policy scan                 seconds, free
        /------------\
```

A good pipeline runs them **cheapest first** and stops at the first failure:

1. `terraform fmt -check -recursive`
2. `terraform init -backend=false` then `terraform validate`
3. `tflint`
4. `checkov` or `trivy config`
5. `terraform test` (plan-mode and mock tests)
6. `terraform plan` against the real environment (module 18)
7. Optional and less often: apply-mode or Terratest in a sandbox project

### What each tool can and cannot see

| Tool | Finds | Cannot find |
|---|---|---|
| `fmt` | Style differences | Anything about meaning |
| `validate` | Syntax, wrong argument names, wrong types, bad references | Values only known after apply, API rules |
| `tflint` | Deprecated syntax, unused variables, provider-specific mistakes (with a ruleset plugin) | Your business rules |
| `checkov` / `trivy` | Insecure settings (public buckets, open firewalls) | Whether it works |
| `terraform test` (plan) | Wrong logic, bad defaults, broken guards | Real API acceptance |
| `terraform test` (apply) / Terratest | Real behavior | Cheap, fast feedback |

## 2. The first tool: `terraform test`

Our config:

```hcl
locals {
  resource_name = "${var.app_name}-${var.environment}"
}

resource "local_file" "config" {
  filename = "${path.module}/out/${local.resource_name}.txt"
  content  = "app=${var.app_name}\nenv=${var.environment}\nreplicas=${var.replicas}\n"

  lifecycle {
    precondition {
      condition     = !(var.environment == "prod" && var.replicas < 2)
      error_message = "prod must run at least 2 replicas."
    }
  }
}
```

A test file lives in a `tests/` folder (or next to your config) and ends in `.tftest.hcl`:

```hcl
variables {
  app_name = "shop"
}

run "name_is_app_dash_environment" {
  command = plan

  variables {
    environment = "prod"
    replicas    = 2
  }

  assert {
    condition     = output.resource_name == "shop-prod"
    error_message = "Expected the name to be shop-prod."
  }
}
```

Line by line:

- The top-level `variables {}` gives defaults for **every** run in the file.
- `run "name"` is one test step. The name should say what is promised.
- `command = plan` means: only plan. Nothing is created.
- A run-level `variables {}` overrides file-level values for this step only.
- `assert` has a `condition` (must be true) and an `error_message` (shown on failure).
- You can assert on outputs, locals through outputs, resource attributes (`local_file.config.filename`) and more. In plan mode, only values known at plan time can be asserted.

Run it:

```bash
terraform init
terraform test
```

### Plan mode versus apply mode

| | `command = plan` | `command = apply` (the default) |
|---|---|---|
| Creates resources | No | Yes, then destroys them at the end of the file |
| Speed | Seconds | Depends on the resources |
| Can check computed values | No (unknown until apply) | Yes |
| Needs credentials | Not with a mock provider | Yes (real provider) |
| Cost | Free | Real |

Note that if you leave out `command`, the default is **apply**. With a real cloud provider, that means real resources. Always write `command` explicitly.

### Runs share state, in order

```hcl
run "create_the_file" {
  command = apply
  variables { environment = "staging"  replicas = 2 }
  assert {
    condition     = fileexists(local_file.config.filename)
    error_message = "The config file should exist after apply."
  }
}

run "content_is_what_we_expect" {
  command = apply
  variables { environment = "staging"  replicas = 2 }
  assert {
    condition     = strcontains(file(local_file.config.filename), "replicas=2")
    error_message = "The file should say replicas=2."
  }
}
```

- Runs in one file execute **in order** and share one state. The second run sees what the first created.
- At the end of the file, Terraform **destroys everything in reverse order**. You get cleanup for free (unless a destroy fails: more on that below).
- Different test files have **separate states**.

## 3. Testing guards: `expect_failures`

Your guard rails are code too. How do you know a validation really rejects bad input? Ask it to.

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

- `expect_failures` lists the objects that **should** fail: a variable with a `validation`, a resource with a `precondition` or `postcondition`, a `check` block, or an output precondition.
- The run **passes only if exactly those fail**. If they do not fail, the test fails. If something else fails, the test also fails.
- For our `precondition`, the target is the resource: `expect_failures = [local_file.config]`.
- For a check block: `expect_failures = [check.dev_is_small]`. A check block normally only warns, but here we prove the warning triggers.

This is how you test "prod needs 2 replicas" without ever making a prod anything.

## 4. Mock providers: the fast, free cloud

To test a GCP module without a project, replace the provider:

```hcl
mock_provider "google" {
  mock_resource "google_storage_bucket" {
    defaults = {
      url = "gs://mock-bucket"
    }
  }
}

variables {
  name   = "demo-bucket-for-tests"
  labels = { owner = "platform" }
}

run "contract_is_safe_by_default" {
  command = apply

  assert {
    condition     = google_storage_bucket.this.uniform_bucket_level_access == true
    error_message = "Uniform access must be on."
  }

  assert {
    condition     = output.url == "gs://mock-bucket"
    error_message = "The url output should pass through the provider value."
  }
}
```

What is happening:

- `mock_provider "google" {}` means: no real calls. Every resource "applies" instantly.
- Values **you set** in your config come back as you set them. Values the cloud would **compute** (ids, urls) are made up. By default, strings become random text.
- `mock_resource ... defaults` sets exact fake values for computed fields.
- That is why this `command = apply` is safe: the apply goes to the mock.
- No `GOOGLE_*` credentials, no network, no project.

Other tools in the same family:

- `override_resource`, `override_data` and `override_module` replace one specific object with fixed values (useful for a data source that would normally call the cloud).
- `mock_data` gives fake results for data sources.
- You can pass fixed values for outputs from other modules when testing in isolation.

### What mocks do **not** prove

- Google accepting your **bucket name** (global uniqueness, allowed characters).
- Permissions, quotas, organization policies.
- Eventual consistency, timing and ordering issues.
- Provider bugs.

> 💡 Mocks prove your **logic**: defaults, conditionals, loops, outputs, guards. Real applies prove your **integration**. You need both, in the right proportions.

## 5. Contract tests for modules

A module is a **product with customers**. Its public contract is:

1. The variables it accepts (and rejects).
2. The outputs it returns (names and types).
3. Its **safe defaults**.

Contract tests lock that in:

```hcl
run "owner_label_is_required" {
  command = plan

  variables {
    labels = { team = "x" }
  }

  expect_failures = [
    var.labels,
  ]
}
```

What to cover in every shared module:

- **Safe by default:** with only required inputs, the resource is secure (uniform access on, public access blocked).
- **Every validation** rejects the bad input it was written for.
- **Every output** exists and has the expected shape. If an output disappears, a test fails before 40 teams find out.
- **Switches work:** turning a feature off or on changes the plan the way you expect.
- **Important invariants** are stated as postconditions in the module and tested with mocks.

Also useful: test the **plan JSON** of a sample stack with a policy tool (module 17). That is a contract test between the platform team and the rules of the company.

## 6. Linters and scanners

### tflint

```hcl
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
```

```bash
tflint --init
tflint --recursive
```

- The bundled `terraform` ruleset flags unused declarations, deprecated syntax, missing version constraints and more.
- Cloud-specific rules come as separate **plugins** (for example one for Google). Check the tflint docs for the current plugin block and version before adding one. Pin the plugin version.

### checkov and trivy

```bash
checkov -d . --framework terraform
trivy config .
```

- They look for insecure settings: public buckets, open firewall rules, missing encryption, privileged roles.
- Expect **false positives**. Handle them with a documented **skip comment** that has a reason, not by turning the whole check off.
- Treat findings by severity. Block on high, report on low, and review the rules every quarter.

### validate is not enough

`terraform validate` checks **structure**, not truth. It happily accepts a bucket name with capital letters, a CIDR that overlaps another, or a region that does not exist. That is why you add validations, tests and plans.

## 7. Terratest and real integration tests

Terratest is a Go library. A test runs `terraform init` and `apply` on a real folder, checks the real world (for example makes an HTTP call or reads the bucket through the cloud API), then runs `destroy`.

```go
// Shape only. Check the Terratest docs for current imports and options.
func TestBucket(t *testing.T) {
    opts := &terraform.Options{TerraformDir: "../examples/bucket"}
    defer terraform.Destroy(t, opts)
    terraform.InitAndApply(t, opts)

    name := terraform.Output(t, opts, "name")
    // ... call the Google Cloud Storage API and check the bucket's settings
}
```

When it earns its keep:

- You must check **behavior** that Terraform cannot see (a load balancer really serves traffic, a firewall really blocks).
- You test a **module that others depend on** against the real cloud before a release.

Costs and risks:

- Slow and costs money. Run on a schedule, or on releases, not on every commit.
- **Orphaned resources** when a run is killed halfway. Mitigate with: a dedicated **sandbox project** per run or per team, unique random names, labels with a run id and an expiry, and a **nightly cleanup job** that deletes anything past its expiry.
- **Quotas and rate limits** when many runs overlap.
- **Flaky tests** from eventual consistency. Retries with a clear limit help. Silent endless retries hide real bugs.
- Since Terraform 1.6, `terraform test` can also run real applies, so many cases that once needed Terratest now fit in `.tftest.hcl` files. Terratest is still the choice when you need real programming (loops, HTTP calls, other SDKs).

## 8. OpenTofu note

OpenTofu has its own `tofu test` with very similar test files, including mocks and overrides. Features can differ by version. If you use both tools, run the tests in both in CI and check the OpenTofu docs for gaps.

## 🏗️ Architect's view

### Trade-offs

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| `fmt` + `validate` only | Free, instant. | Finds only the shallowest errors. | Minimum for every repo |
| + tflint / checkov | Cheap, catches risky patterns. | Noise, rule maintenance. | Every shared repo |
| `terraform test` plan + mocks | Fast, free, no credentials. | Does not prove the real API accepts it. | Default for modules |
| `terraform test` apply (real provider) | Real behavior, built in. | Slow, costs, needs credentials and cleanup. | Few critical modules, scheduled |
| Terratest | Full power of Go. Checks live behavior. | Another language and toolchain. Slowest. | Complex end-to-end flows |
| Plan on real env in CI | Shows true effect on real state. | Only for stacks, not for module logic. | Every stack change |
| Manual review only | Zero tooling. | Does not scale. Humans miss things. | Never as the only layer |

### Failure modes and blast radius

- **Untested shared module:** a bug is multiplied by the number of consumers. Tests live in the module repo and run before every tag.
- **Mock lies:** a test passes with a mock and fails on the real API. Keep a thin real-apply layer.
- **Leaked test resources:** cost and quota loss. Use a sandbox project, labels with expiry and a cleanup job.
- **Flaky suite:** the team learns to ignore red. Quarantine flaky tests quickly, then fix or delete them.
- **Test credentials too strong:** a test with owner rights can damage anything. Give the test identity rights only in the sandbox project.
- **Apply-mode tests in the main pipeline:** a stuck test blocks every deployment. Keep them in a separate scheduled workflow.

### Limits

- Plan-mode assertions only see known values. Computed values are unknown until apply (or mocked).
- Mock-generated values may not match real formats (for example, a made-up id that is not a valid URL). Set defaults for fields your code parses.
- Test runtime grows with the number of runs. Keep files small and focused.
- `terraform test` finds tests in the working directory and in `tests/` by default. Check the docs for the `-test-directory` option if your layout differs.

### Security

- Test code is code. Review it. Never put real credentials in test files.
- Scanners should run on every PR, not only the nightly job.
- Test identities: separate service account, no access to production state or projects.
- The plan file and test output can contain secret values (module 09). Do not upload them as public artifacts.

### Cost

- The cheapest bug is the one caught by `validate`. The most expensive is one found in production.
- Each real apply costs cloud money plus engineer time waiting. Measure suite time and cost. Move checks **down** the pyramid when possible.
- Idle sandbox resources: schedule cleanup and set budget alerts on the sandbox project.

### Anti-patterns

- Only manual testing after merge.
- One giant end-to-end test for everything.
- Tests that assert implementation details (exact resource counts) instead of promises.
- Mock-only testing for a module that has never touched the real cloud.
- Skipping scanner findings with no recorded reason.
- Test files that depend on the order of different files (each file has its own state).
- Ignoring red builds.

### What big teams do

- Every shared module has a `tests/` folder with plan-mode tests and mocks, run on every PR.
- A **release gate** for modules: a real-apply integration test in a sandbox project before a tag.
- A pipeline that runs fmt, validate, lint, scan, test, then plan (module 18).
- Policy-as-code on plan JSON (module 17).
- A cleanup job and budget alerts for the test project.
- Test results and coverage of module contracts tracked as a platform metric.

## 🧪 Hands-on

Everything here is free. Work from this folder.

1. **Init and run the cheap checks.**

   ```bash
   terraform init
   terraform fmt -check -recursive
   terraform validate
   ```

   ✅ You should see no output from `fmt` (everything is formatted) and `Success! The configuration is valid.`

2. **Run all the tests.**

   ```bash
   terraform test
   ```

   ✅ You should see two files, `tests/apply.tftest.hcl` and `tests/unit.tftest.hcl`, with `pass` for every run and `Success! 8 passed, 0 failed.`

   **What just happened?** The unit file only planned. The apply file really wrote a local file under `out/`, checked it, then removed it ("tearing down").

3. **Run one file or one scenario with more detail.**

   ```bash
   terraform test -filter=tests/unit.tftest.hcl -verbose
   ```

   ✅ In verbose mode you see the plan or state details for each run.

4. **Break something on purpose.** In `main.tf`, change `var.replicas < 2` to `var.replicas < 1`. Then:

   ```bash
   terraform test
   ```

   ✅ You should see `prod_needs_two_replicas` **fail** with a message saying it expected a failure but none happened. **What just happened?** The guard no longer fires, and the test noticed. Undo the change.

5. **Test the module with a mock Google provider.**

   ```bash
   cd modules/bucket
   terraform init
   terraform test
   cd ../..
   ```

   ✅ You should see `Success! 3 passed, 0 failed.` No credentials were needed. Try breaking the module (set `uniform_bucket_level_access = false`) and re-run to watch the contract test fail.

6. **Optional scanners** (if installed):

   ```bash
   tflint --init && tflint --recursive
   checkov -d modules/bucket --framework terraform
   ```

   ✅ You should get a report. Read each finding, and decide: fix, or skip with a written reason.

## 🧹 Clean up

```bash
rm -rf out .terraform .terraform.lock.hcl modules/bucket/.terraform modules/bucket/.terraform.lock.hcl
```

✅ The `out/` folder only appears if a test is interrupted. Nothing was created in any cloud.

## ⚠️ Common mistakes

1. Leaving out `command` and getting an **apply** with a real provider.
2. Using `expect_failures` for the wrong object (the resource instead of the variable, or the reverse).
3. Asserting on values that are only known after apply in a plan-mode run.
4. Mocks returning random strings for fields your code parses.
5. Believing a green mock suite means the real cloud will accept the change.
6. Skipping `terraform init` in the module folder before `terraform test`.
7. Giving the test pipeline production credentials.
8. No cleanup plan for integration tests.
9. Treating `validate` as a test suite.
10. Tests that depend on test-file execution order.

## ✅ Check yourself

**Practitioner**

1. What does `expect_failures = [var.environment]` do, and when does the run pass?

<details><summary>Answer</summary>
It says the run should fail on that variable's validation. The run passes if that failure happens, and fails if it does not (or if a different object fails).
</details>

2. What is the default `command` of a run block, and why does it matter?

<details><summary>Answer</summary>
`apply`. With a real provider this creates real resources. Always set `command` explicitly, and use mock providers for fast tests.
</details>

3. Why can a plan-mode test not assert on a bucket's `url`?

<details><summary>Answer</summary>
The url is computed by the cloud, so it is unknown at plan time. Use a mock provider default or an apply-mode run.
</details>

4. Two runs in one file: does the second see the first one's resources?

<details><summary>Answer</summary>
Yes, runs in a file share state and execute in order. A different file has its own state. Everything is destroyed in reverse order at the end of the file.
</details>

**Architect**

5. Design the test strategy for a module used by 40 teams.

<details><summary>Answer</summary>
Contract tests (safe defaults, every validation, every output) in plan mode with mocks on every PR. Lint and scan in CI. A release gate that runs one real apply in a sandbox project before tagging a version. Semantic versioning, so a breaking contract change is a major version. Examples folder as living documentation and as the Terratest or apply-mode fixture. Cleanup job and budget alert on the sandbox.
</details>

6. Your integration suite takes 40 minutes and is flaky. What do you change?

<details><summary>Answer</summary>
Push logic checks down to plan-mode and mock tests. Keep only a thin set of real applies, run them on a schedule or on release rather than every commit, and run them in parallel in isolated sandbox projects. Remove arbitrary sleeps in favor of bounded retries on known eventual-consistency points. Quarantine and fix flaky tests, and track suite time and flake rate as metrics.
</details>

## 🎤 Interview questions

<details><summary>1. What is the difference between `terraform validate` and `terraform test`?</summary>

`validate` checks that the configuration is well formed (syntax, types, references) without running anything. `terraform test` actually runs plans or applies and checks your assertions about behavior.
</details>

<details><summary>2. When would you use a mock provider?</summary>

For fast, free, credential-less tests of module logic: defaults, conditionals, loops, outputs and guards. Not for proving that the real API accepts the request.
</details>

<details><summary>3. How do you test that a validation rule works?</summary>

A run block with bad input and `expect_failures` pointing at the variable. It passes only if the validation rejects the input.
</details>

<details><summary>4. How do you avoid leaked resources from integration tests?</summary>

Use a dedicated sandbox project, random unique names, labels with an owner and expiry, destroy in `defer` or at end of file, and a scheduled cleanup job. Add budget alerts.
</details>

<details><summary>5. Terratest or `terraform test`?</summary>

Start with `terraform test` (built in, HCL, mocks). Use Terratest when you need real code to interact with the deployed system: HTTP calls, SDKs, complex retries.
</details>

<details><summary>6. How do you keep tests from slowing delivery?</summary>

Run them as a pyramid: cheap ones on every commit, plan-mode tests on every PR, real applies on a schedule or release. Parallelize, keep files focused, and measure.
</details>

## 📚 Official docs

- Tests: https://developer.hashicorp.com/terraform/language/tests
- Mock providers and overrides (in the tests documentation): https://developer.hashicorp.com/terraform/language/tests#mock-providers
- `terraform test` command: https://developer.hashicorp.com/terraform/cli/commands/test
- Custom conditions (preconditions, postconditions, check blocks): https://developer.hashicorp.com/terraform/language/expressions/custom-conditions
- tflint: https://github.com/terraform-linters/tflint
- checkov: https://www.checkov.io/
- trivy config scanning: https://trivy.dev/latest/docs/scanner/misconfiguration/
- Terratest: https://terratest.gruntwork.io/
- OpenTofu tests: https://opentofu.org/docs/cli/commands/test/

**Previous:** [15-gke-production-with-terraform](../15-gke-production-with-terraform/Readme.md)  |  **Next:** [17-policy-as-code-and-cost-guardrails](../17-policy-as-code-and-cost-guardrails/Readme.md)
