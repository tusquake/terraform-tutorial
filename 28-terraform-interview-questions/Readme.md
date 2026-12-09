# Terraform Interview Questions  🏗️

About 150 questions and answers, grouped by topic, easiest first. Try to answer out loud **before** you open each answer. Answers are short and in plain language. Where a question matches a tutorial module, the module number is shown so you can revisit it.

## 🧠 How to use this page (the analogy)

Think of **flash cards**. The question is on the front. You say your answer. Then you flip the card (open the answer) and compare.

| Flash cards | This page |
| --- | --- |
| A stack per subject | A section per topic |
| Easy cards first | Beginner topics first, then state, modules, GCP, and real-world scenarios |
| Flip to check | Click the arrow to open the answer |

> ⚠️ **Where the analogy breaks:** memorising words is not enough. Interviewers follow up with "why?" and "what would you do if...?". Practise with the hands-on modules too.

## ⚡ In one minute

- Start with sections 1 to 4. They cover most junior interviews.
- Sections 5 to 9 are for people who have used Terraform on a team.
- Section 10 are scenario questions: think about **steps and safety**, not just commands.
- If you do not know an answer, say how you would find out (`terraform plan`, the docs, the state).

## 📑 Topics

1. Basics and IaC
2. Core workflow and CLI
3. Providers, resources and data sources
4. Variables, outputs, locals and expressions
5. State
6. Modules
7. Loops, conditions and lifecycle
8. Workspaces, environments and structure
9. Secrets, security and CI/CD
10. GCP specific
11. Scenarios and troubleshooting

---

## 1. Basics and IaC

<details><summary><b>1. What is Terraform?</b></summary>

An open-source tool that lets you describe cloud and other infrastructure in text files and then create, change and delete it with commands. (Module 01)

</details>

<details><summary><b>2. What is Infrastructure as Code (IaC)?</b></summary>

Managing servers, networks and other infrastructure through code files instead of clicking in a console. The code can be stored in git, reviewed and repeated.

</details>

<details><summary><b>3. Why use IaC instead of the console?</b></summary>

Repeatable, reviewable, versioned, less human error, easy to copy to another environment, and easy to delete cleanly.

</details>

<details><summary><b>4. What language does Terraform use?</b></summary>

HCL, HashiCorp Configuration Language. Files end in `.tf`. JSON is also possible (`.tf.json`) but rare.

</details>

<details><summary><b>5. Is Terraform declarative or imperative?</b></summary>

Declarative. You describe the end result you want, not the steps. Terraform works out the steps.

</details>

<details><summary><b>6. What is the difference between Terraform and Ansible?</b></summary>

Terraform mainly **creates and manages infrastructure** (networks, VMs, buckets). Ansible mainly **configures software inside machines**. They are often used together.

</details>

<details><summary><b>7. What is the difference between Terraform and a cloud-native tool like Google Deployment Manager or CloudFormation?</b></summary>

The cloud-native tools work for one cloud only. Terraform works across many clouds and services using providers.

</details>

<details><summary><b>8. What does "cloud agnostic" mean here?</b></summary>

The same tool and workflow work for many providers. The resources themselves are still provider specific (a Google bucket is not an AWS bucket).

</details>

<details><summary><b>9. What are the advantages of Terraform?</b></summary>

Declarative, many providers, a plan before changes, state tracking, reusable modules, large community, and a dependency graph that orders actions automatically.

</details>

<details><summary><b>10. What is the license situation of Terraform?</b></summary>

Terraform moved from an open-source license to the Business Source License in 2023. OpenTofu is a community fork that stays open source. The syntax and workflow are almost the same. Check current terms if licensing matters to your company.

</details>

<details><summary><b>11. What is a "resource" in Terraform?</b></summary>

One piece of infrastructure you want to exist, such as a VM, a bucket or a firewall rule. Declared with a `resource` block. (Module 04)

</details>

<details><summary><b>12. What is idempotency?</b></summary>

Running the same code again gives the same result and makes no extra changes. If nothing changed, `apply` does nothing.

</details>

<details><summary><b>13. What is immutable infrastructure?</b></summary>

Instead of changing a running thing in place, you replace it with a new one. Terraform sometimes does this when a setting cannot be changed in place ("must be replaced").

</details>

<details><summary><b>14. What file extension do Terraform files have?</b></summary>

`.tf` for configuration, `.tfvars` for variable values, `.tftest.hcl` for tests.

</details>

---

## 2. Core workflow and CLI

<details><summary><b>15. What is the basic Terraform workflow?</b></summary>

Write, `init`, `plan`, `apply`, and later `destroy`. (Module 03)

</details>

<details><summary><b>16. What does `terraform init` do?</b></summary>

Prepares the folder: downloads providers, downloads modules, sets up the backend and creates the lock file.

</details>

<details><summary><b>17. What does `terraform plan` do?</b></summary>

Compares your code, the state and the real world, then shows what would be created, changed or destroyed. It changes nothing.

</details>

<details><summary><b>18. What does `terraform apply` do?</b></summary>

Makes the changes shown in the plan and updates the state. It asks for `yes` unless you pass `-auto-approve`.

</details>

<details><summary><b>19. What does `terraform destroy` do?</b></summary>

Deletes everything managed by the current config and state. It is the same as applying a plan that removes all resources.

</details>

<details><summary><b>20. What does `-auto-approve` do and when is it safe?</b></summary>

It skips the confirmation question. Use it only in automation after a plan was already reviewed. Never casually on real environments.

</details>

<details><summary><b>21. What does `terraform validate` check?</b></summary>

That the configuration is syntactically valid and internally consistent. It does not contact the cloud. (Module 24)

</details>

<details><summary><b>22. What does `terraform fmt` do?</b></summary>

Rewrites files into the standard style. `-check` only reports. `-recursive` includes sub folders.

</details>

<details><summary><b>23. What does `terraform show` do?</b></summary>

Prints the current state or a saved plan file in readable form.

</details>

<details><summary><b>24. What is `terraform output`?</b></summary>

Prints the output values stored in state. `terraform output -raw name` prints one value with no quotes.

</details>

<details><summary><b>25. What is a saved plan file and why use it?</b></summary>

`terraform plan -out=tfplan` saves the plan. `terraform apply tfplan` applies exactly that plan, so what was reviewed is what runs.

</details>

<details><summary><b>26. What does `terraform console` do?</b></summary>

An interactive prompt to try expressions and functions against your config and state.

</details>

<details><summary><b>27. What does `terraform graph` do?</b></summary>

Outputs the dependency graph in DOT format so you can draw it.

</details>

<details><summary><b>28. What is `terraform plan -refresh-only`?</b></summary>

Shows differences between state and the real world without proposing code changes. Used to detect drift.

</details>

<details><summary><b>29. What does `-target` do and why avoid it?</b></summary>

It limits the run to one resource and its dependencies. It can skip other needed changes and leave things inconsistent, so keep it for emergencies.

</details>

<details><summary><b>30. What does `-var` and `-var-file` do?</b></summary>

`-var "name=value"` sets one variable. `-var-file=dev.tfvars` loads many values from a file.

</details>

<details><summary><b>31. What is the `.terraform.lock.hcl` file?</b></summary>

It records the exact provider versions and checksums chosen by `init`. Commit it so everyone uses the same versions.

</details>

<details><summary><b>32. What is the `.terraform` folder?</b></summary>

A local cache of downloaded providers and modules. Do not commit it.

</details>

<details><summary><b>33. How do you upgrade providers?</b></summary>

Change the version constraint and run `terraform init -upgrade`. Review the plan and commit the new lock file.

</details>

<details><summary><b>34. Which environment variable turns on debug logs?</b></summary>

`TF_LOG=DEBUG` (or `TRACE`). Add `TF_LOG_PATH=file.log` to write to a file.

</details>

<details><summary><b>35. What does `terraform apply -replace=ADDRESS` do?</b></summary>

Forces that one resource to be destroyed and recreated. It replaces the old `taint` command.

</details>

<details><summary><b>36. What does `terraform taint` do?</b></summary>

Marks a resource to be recreated on next apply. It is deprecated. Use `-replace` instead.

</details>

---

## 3. Providers, resources and data sources

<details><summary><b>37. What is a provider?</b></summary>

A plugin that teaches Terraform how to talk to a service (Google Cloud, AWS, GitHub...). (Module 04)

</details>

<details><summary><b>38. How do you tell Terraform which provider version to use?</b></summary>

In `required_providers`, with `source` and `version`, for example `version = "~> 6.0"`.

</details>

<details><summary><b>39. Explain `~> 6.0`.</b></summary>

The "pessimistic" operator. It allows 6.x (6.1, 6.50) but not 7.0.

</details>

<details><summary><b>40. Where do providers come from?</b></summary>

The Terraform Registry (registry.terraform.io) by default. Source format: `hashicorp/google`.

</details>

<details><summary><b>41. What is a provider alias?</b></summary>

A second configuration of the same provider, for example another region or project. You select it with `provider = google.other`.

</details>

<details><summary><b>42. How does the Google provider authenticate?</b></summary>

Usually with Application Default Credentials (`gcloud auth application-default login`), or a service account through impersonation or Workload Identity Federation in CI. (Modules 19 and 25)

</details>

<details><summary><b>43. What is a data source?</b></summary>

A read-only lookup of something that already exists. Declared with `data`. It does not create anything. (Module 07)

</details>

<details><summary><b>44. Difference between a resource and a data source?</b></summary>

A resource is created and managed by Terraform. A data source only reads existing information.

</details>

<details><summary><b>45. How do you reference a resource attribute?</b></summary>

`<type>.<name>.<attribute>`, for example `google_compute_network.main.id`.

</details>

<details><summary><b>46. How do you reference a data source?</b></summary>

`data.<type>.<name>.<attribute>`.

</details>

<details><summary><b>47. What is an implicit dependency?</b></summary>

When one resource uses another's attribute, Terraform knows to create the other first. No extra code is needed. (Module 10)

</details>

<details><summary><b>48. What is an explicit dependency?</b></summary>

Using `depends_on = [...]` when a dependency exists but is not visible through a reference.

</details>

<details><summary><b>49. What does `random_id` or `random_string` give you?</b></summary>

A random value stored in state, stable between runs. Handy for unique names such as bucket names.

</details>

<details><summary><b>50. What is `terraform_data`?</b></summary>

A built-in resource that stores a value and can trigger provisioners. It replaces the older `null_resource`. (Module 17)

</details>

---

## 4. Variables, outputs, locals and expressions

<details><summary><b>51. What are input variables?</b></summary>

Named inputs that make code reusable. Declared with `variable`, used as `var.name`. (Module 05)

</details>

<details><summary><b>52. List the ways to set a variable.</b></summary>

Default in the block, `-var`, `-var-file`, `terraform.tfvars`, `*.auto.tfvars`, and `TF_VAR_name` environment variables.

</details>

<details><summary><b>53. What is the order of precedence for variable values?</b></summary>

Lowest to highest: defaults, environment variables, `terraform.tfvars`, `*.auto.tfvars`, then `-var` and `-var-file` on the command line (last one wins).

</details>

<details><summary><b>54. What types can a variable have?</b></summary>

Primitives: `string`, `number`, `bool`. Collections: `list`, `set`, `map`. Structural: `object`, `tuple`. Plus `any`.

</details>

<details><summary><b>55. What is the difference between a list and a set?</b></summary>

A list is ordered and may repeat items. A set is unordered and unique.

</details>

<details><summary><b>56. What is the difference between a map and an object?</b></summary>

A map has keys of one value type. An object has named attributes that can each have a different type.

</details>

<details><summary><b>57. How do you validate input?</b></summary>

A `validation` block with a `condition` and an `error_message` inside the variable.

</details>

<details><summary><b>58. What does `sensitive = true` do?</b></summary>

Hides the value in plan and output. It is still stored in state in plain text. (Module 18)

</details>

<details><summary><b>59. What is an output?</b></summary>

A value shown after apply and available to other modules or tools. Declared with `output`. (Module 06)

</details>

<details><summary><b>60. What are locals?</b></summary>

Named expressions inside a module, like private variables. Used to avoid repeating yourself. Referenced as `local.name`.

</details>

<details><summary><b>61. When use a local instead of a variable?</b></summary>

When the value is calculated inside the module and callers should not change it.

</details>

<details><summary><b>62. What is string interpolation?</b></summary>

Embedding values in strings: `"${var.app}-${var.env}"`.

</details>

<details><summary><b>63. What is the conditional expression?</b></summary>

`condition ? true_value : false_value`. (Module 08)

</details>

<details><summary><b>64. What is a `for` expression?</b></summary>

A way to build a list or map from another one: `[for s in var.names : upper(s)]`.

</details>

<details><summary><b>65. What is the splat expression?</b></summary>

A short way to take one attribute from many items: `aws_instance.web[*].id`.

</details>

<details><summary><b>66. Name some common built-in functions.</b></summary>

`length`, `join`, `split`, `lookup`, `merge`, `concat`, `format`, `toset`, `tolist`, `cidrsubnet`, `file`, `jsonencode`, `try`, `coalesce`. (Module 16)

</details>

<details><summary><b>67. What does `merge` do?</b></summary>

Combines several maps into one. Later maps win on duplicate keys. Often used for labels.

</details>

<details><summary><b>68. What does `try` do?</b></summary>

Returns the first expression that does not error. Good for optional values.

</details>

<details><summary><b>69. What does `cidrsubnet` do?</b></summary>

Calculates a smaller network range from a bigger one, for example slicing `10.0.0.0/16` into `/24` blocks.

</details>

<details><summary><b>70. Can you write your own functions in Terraform?</b></summary>

Not in the core language (newer versions allow provider-defined functions). Use `locals` and expressions instead.

</details>

<details><summary><b>71. What is the `path.module` value?</b></summary>

The folder of the current module. Use it to build file paths that work from anywhere.

</details>

<details><summary><b>72. What is a heredoc?</b></summary>

A multi-line string written between `<<-EOT` and `EOT`. Used for scripts and policies.

</details>

<details><summary><b>73. What is `jsonencode` for?</b></summary>

Turns a Terraform value into a JSON string. Safer than writing JSON by hand.

</details>

<details><summary><b>74. What are `precondition` and `postcondition`?</b></summary>

Checks inside a resource's `lifecycle` block. A precondition runs before, a postcondition after. They fail the run with your error message.

</details>

---

## 5. State

<details><summary><b>75. What is Terraform state?</b></summary>

A file (usually `terraform.tfstate`) where Terraform records which real resources belong to your config. (Module 11)

</details>

<details><summary><b>76. Why does Terraform need state?</b></summary>

To map your code to real resources, to know what exists, to speed up planning and to track dependencies and metadata.

</details>

<details><summary><b>77. Should you commit state to git?</b></summary>

No. It can contain secrets and it causes conflicts. Use a remote backend.

</details>

<details><summary><b>78. Can you edit state by hand?</b></summary>

You should not. Use `terraform state` commands so the file stays valid.

</details>

<details><summary><b>79. What is a backend?</b></summary>

The place state is stored and how operations run. Local file by default. Remote examples: `gcs`, `s3`, `azurerm`. (Module 14)

</details>

<details><summary><b>80. Why use a remote backend?</b></summary>

Shared state for the team, locking, backups, encryption and safe use from CI.

</details>

<details><summary><b>81. How do you configure the GCS backend?</b></summary>

```hcl
terraform {
  backend "gcs" {
    bucket = "my-state-bucket"
    prefix = "dev"
  }
}
```

The bucket must exist already. Turn on object versioning on it.

</details>

<details><summary><b>82. What is state locking?</b></summary>

A lock that stops two people from changing the same state at once. The GCS backend supports it automatically.

</details>

<details><summary><b>83. What do you do about a stuck lock?</b></summary>

First make sure no run is active. Then `terraform force-unlock LOCK_ID`. Use with care.

</details>

<details><summary><b>84. Can you use variables in the backend block?</b></summary>

No. Backend settings cannot use variables. Use `-backend-config` files or flags instead.

</details>

<details><summary><b>85. What does `terraform state list` do?</b></summary>

Lists all resource addresses in state.

</details>

<details><summary><b>86. What does `terraform state show ADDRESS` do?</b></summary>

Shows the recorded attributes of one resource.

</details>

<details><summary><b>87. What does `terraform state mv` do?</b></summary>

Changes a resource's address in state, for example after renaming it in code, without destroying it. (Module 12)

</details>

<details><summary><b>88. What does `terraform state rm` do?</b></summary>

Removes a resource from state without deleting the real thing. Terraform then forgets it.

</details>

<details><summary><b>89. What is `terraform import`?</b></summary>

Brings an existing real resource under Terraform control by adding it to state. You still need matching code.

</details>

<details><summary><b>90. What is an `import` block?</b></summary>

A newer, code-based way to import (Terraform 1.5+). You declare `import { to = ..., id = ... }` and `plan`/`apply` performs it. It can also generate code with `-generate-config-out`.

</details>

<details><summary><b>91. What is a `moved` block?</b></summary>

Tells Terraform that a resource or module was renamed or moved, so it updates state instead of destroying and recreating. (Module 12)

</details>

<details><summary><b>92. What is a `removed` block?</b></summary>

Removes a resource from state (and optionally keeps the real thing) in a code-reviewed way, instead of `state rm`.

</details>

<details><summary><b>93. What is drift?</b></summary>

The real world changed outside Terraform so it no longer matches state or code. (Module 26)

</details>

<details><summary><b>94. How do you detect drift?</b></summary>

`terraform plan` or `terraform plan -refresh-only`, ideally on a schedule in CI.

</details>

<details><summary><b>95. What is `terraform refresh`?</b></summary>

Updates state to match the real world. It is deprecated as a separate command. Use `plan -refresh-only` and `apply -refresh-only`.

</details>

<details><summary><b>96. What is `terraform_remote_state`?</b></summary>

A data source that reads outputs from another configuration's state. It couples configs together, so use it carefully.

</details>

<details><summary><b>97. What do you do if state is lost or corrupted?</b></summary>

Restore from the bucket's object versioning or a backup. If none exists you must re-import every resource. That is why versioning is important.

</details>

<details><summary><b>98. Does state hold secrets?</b></summary>

Yes. Passwords and keys can appear in plain text. Encrypt the bucket, restrict access, and prefer secret managers. (Module 18)

</details>

<details><summary><b>99. What is `terraform state pull` and `push`?</b></summary>

`pull` prints the remote state. `push` uploads a local file as the state. Push is dangerous and rarely needed.

</details>

---

## 6. Modules

<details><summary><b>100. What is a module?</b></summary>

A folder of Terraform files that you can call from other code. It is Terraform's way of reusing code. (Module 13)

</details>

<details><summary><b>101. What is the root module?</b></summary>

The folder where you run Terraform commands.

</details>

<details><summary><b>102. How do you call a module?</b></summary>

```hcl
module "network" {
  source      = "./modules/network"
  name_prefix = "app-dev"
}
```

</details>

<details><summary><b>103. How does a module send data back?</b></summary>

Through `output` blocks. The caller reads them as `module.network.network_id`.

</details>

<details><summary><b>104. What are the standard files of a module?</b></summary>

`main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, and a `README`.

</details>

<details><summary><b>105. Where can a module's source come from?</b></summary>

A local path, the Terraform Registry, a git repo (`git::https://...?ref=v1.0.0`), a bucket, and more.

</details>

<details><summary><b>106. How do you version a module?</b></summary>

Registry: `version = "~> 1.2"`. Git: `?ref=v1.2.0`. Local paths have no version.

</details>

<details><summary><b>107. Can a module have its own provider settings?</b></summary>

Child modules should not configure providers. They declare `required_providers` and the root passes the configuration. Use `providers = { ... }` to pass aliases.

</details>

<details><summary><b>108. Can modules call other modules?</b></summary>

Yes (nested modules), but keep nesting shallow so it stays readable.

</details>

<details><summary><b>109. Can you use `count` or `for_each` on a module?</b></summary>

Yes, since Terraform 0.13.

</details>

<details><summary><b>110. When should you create a module?</b></summary>

When you repeat the same group of resources, or want a clear interface for a part of the system. Do not wrap a single resource with no extra value.

</details>

<details><summary><b>111. What is the Terraform Registry?</b></summary>

A public library of providers and modules at registry.terraform.io.

</details>

<details><summary><b>112. How do you make module inputs optional?</b></summary>

Give the variable a `default`. Variables without a default are required.

</details>

<details><summary><b>113. What does `terraform get` do?</b></summary>

Downloads modules. `terraform init` already does this.

</details>

---

## 7. Loops, conditions and lifecycle

<details><summary><b>114. What does `count` do?</b></summary>

Creates N copies of a resource, indexed 0, 1, 2. Access with `count.index`. (Module 09)

</details>

<details><summary><b>115. What does `for_each` do?</b></summary>

Creates one copy per item of a map or set. Access with `each.key` and `each.value`.

</details>

<details><summary><b>116. Why prefer `for_each` over `count` for lists?</b></summary>

With `count`, removing an item in the middle shifts the indexes and Terraform may destroy and recreate the wrong items. `for_each` uses stable keys.

</details>

<details><summary><b>117. Can `for_each` use a list directly?</b></summary>

Not a plain list of strings. Convert with `toset(...)`, or use a map.

</details>

<details><summary><b>118. What is a `dynamic` block?</b></summary>

A way to generate repeated nested blocks (like several `allow` blocks in a firewall) from a collection.

</details>

<details><summary><b>119. How do you make a resource conditional?</b></summary>

`count = var.enabled ? 1 : 0`.

</details>

<details><summary><b>120. What is the `lifecycle` block?</b></summary>

Controls how Terraform handles a resource: `create_before_destroy`, `prevent_destroy`, `ignore_changes`, `replace_triggered_by`. (Module 10)

</details>

<details><summary><b>121. What is `prevent_destroy`?</b></summary>

Makes any plan that would destroy the resource fail. Protects databases and buckets from accidents.

</details>

<details><summary><b>122. What is `create_before_destroy`?</b></summary>

When a resource must be replaced, create the new one first, then delete the old one. Avoids downtime.

</details>

<details><summary><b>123. What is `ignore_changes`?</b></summary>

Tells Terraform to ignore changes to listed attributes (for example something another system edits).

</details>

<details><summary><b>124. What is `replace_triggered_by`?</b></summary>

Replaces a resource when another resource or attribute changes.

</details>

<details><summary><b>125. What is a provisioner and should you use it?</b></summary>

A way to run scripts on a resource after creation (`local-exec`, `remote-exec`). It is a last resort. Prefer startup scripts, images or config tools. (Module 17)

</details>

<details><summary><b>126. What does `depends_on` do?</b></summary>

Forces an ordering when Terraform cannot see the dependency from references.

</details>

<details><summary><b>127. Which resources are created in parallel?</b></summary>

Those without dependencies on each other. Terraform builds a graph and runs independent parts in parallel (default 10 at a time, `-parallelism`).

</details>

---

## 8. Workspaces, environments and structure

<details><summary><b>128. What is a workspace?</b></summary>

A named, separate state inside the same config and backend. Default is `default`. (Module 15)

</details>

<details><summary><b>129. How do you create and switch workspaces?</b></summary>

`terraform workspace new dev`, `terraform workspace select dev`, `terraform workspace list`.

</details>

<details><summary><b>130. Are workspaces good for separating prod and dev?</b></summary>

They share code and backend, so mistakes are easy. Many teams prefer separate folders and states per environment for strong isolation. (Module 26)

</details>

<details><summary><b>131. How do you use the workspace name in code?</b></summary>

`terraform.workspace`.

</details>

<details><summary><b>132. How do you structure a multi-environment project?</b></summary>

`modules/` for shared code and `envs/dev`, `envs/prod` that call the modules with different values and their own backend.

</details>

<details><summary><b>133. What does `required_version` do?</b></summary>

Makes Terraform refuse to run if its own version does not match the constraint.

</details>

<details><summary><b>134. How do you keep naming consistent?</b></summary>

One `name_prefix` local such as `app-env` and use it in all resource names.

</details>

<details><summary><b>135. What are `.auto.tfvars` files?</b></summary>

Files Terraform loads automatically without `-var-file`.

</details>

<details><summary><b>136. What is a good `.gitignore` for Terraform?</b></summary>

Ignore `.terraform/`, `*.tfstate`, `*.tfstate.*`, `crash.log`, and any file with real secrets. Keep `.terraform.lock.hcl`.

</details>

---

## 9. Secrets, security and CI/CD

<details><summary><b>137. How should you handle secrets in Terraform?</b></summary>

Keep them out of code and git. Read them from a secret manager or environment variables, mark variables `sensitive`, and protect the state. Newer versions also support ephemeral values that are not stored in state. (Module 18)

</details>

<details><summary><b>138. How do you pass a secret variable safely?</b></summary>

With `TF_VAR_name` from a secret store at run time, never in a committed file.

</details>

<details><summary><b>139. What is least privilege?</b></summary>

Giving an identity only the permissions it needs. For example the VMs may read one bucket, not all storage.

</details>

<details><summary><b>140. What tools scan Terraform for security problems?</b></summary>

`checkov`, `tfsec`, `trivy`. (Module 24)

</details>

<details><summary><b>141. What is `tflint`?</b></summary>

A linter that finds likely mistakes such as unused variables or invalid machine types.

</details>

<details><summary><b>142. What is `terraform test`?</b></summary>

A built-in test runner (1.6+) that runs `.tftest.hcl` files with assertions, using `plan` or `apply`.

</details>

<details><summary><b>143. What should a CI pipeline for Terraform do?</b></summary>

On pull request: fmt check, validate, test, security scan, plan and post the plan. After merge: apply, ideally with an approval step. (Module 25)

</details>

<details><summary><b>144. How does CI log in to GCP without a key file?</b></summary>

Workload Identity Federation. The CI provider issues a short-lived OIDC token that Google exchanges for access to a service account.

</details>

<details><summary><b>145. Why is a service account key risky?</b></summary>

It is a long-lived password in a file that is easy to leak and does not rotate automatically.

</details>

<details><summary><b>146. What are Sentinel and OPA?</b></summary>

Policy-as-code tools that check plans against rules (for example "no public buckets") before apply. Sentinel is HashiCorp's (paid platforms). OPA is open source.

</details>

<details><summary><b>147. What is HCP Terraform (Terraform Cloud)?</b></summary>

HashiCorp's hosted service for remote runs, state storage, access control and policy checks.

</details>

<details><summary><b>148. What is Atlantis?</b></summary>

An open-source tool that runs `plan` and `apply` from pull request comments on your own server.

</details>

---

## 10. GCP specific

<details><summary><b>149. How do you set the project and region for the Google provider?</b></summary>

In the `provider "google"` block: `project`, `region`, `zone`. Take them from variables, never hardcode. (Module 19)

</details>

<details><summary><b>150. Name a few Google resources you built in this tutorial.</b></summary>

`google_compute_network`, `google_compute_subnetwork`, `google_compute_firewall`, `google_compute_instance`, `google_storage_bucket`, `google_container_cluster`. (Modules 20 to 23)

</details>

<details><summary><b>151. Why must you enable APIs in GCP?</b></summary>

Each service (Compute, Storage...) has an API that must be enabled in the project before use. You can enable it with `google_project_service` or `gcloud services enable`.

</details>

<details><summary><b>152. What is `google_project_iam_member` vs `_binding` vs `_policy`?</b></summary>

`_member` adds one member to a role without touching others (safest). `_binding` owns all members of one role. `_policy` owns the whole project policy (dangerous, can lock you out).

</details>

<details><summary><b>153. What are labels in GCP?</b></summary>

Key/value tags on resources used for ownership, cost reports and filtering.

</details>

<details><summary><b>154. Why are bucket names a problem for Terraform?</b></summary>

They are globally unique. Use a random suffix or a project-based prefix.

</details>

<details><summary><b>155. What does `uniform_bucket_level_access` do?</b></summary>

Makes IAM the only way to control access to the bucket, not old object ACLs.

</details>

<details><summary><b>156. What is `google` vs `google-beta` provider?</b></summary>

`google-beta` exposes features still in preview. Use it only when you need those.

</details>

<details><summary><b>157. What is a VPC in GCP, and is it regional?</b></summary>

A virtual private network. In GCP a VPC is global, and its subnets are regional.

</details>

<details><summary><b>158. How do firewall rules pick which VMs they apply to?</b></summary>

By `target_tags` or `target_service_accounts`. Without targets the rule applies to every VM in the network.

</details>

<details><summary><b>159. What is a managed instance group?</b></summary>

A set of identical VMs from one template, kept at a target size with auto-healing and optional autoscaling. (Module 27)

</details>

<details><summary><b>160. How can you create a GKE cluster safely with Terraform?</b></summary>

Use a separate node pool resource, set `deletion_protection` thoughtfully, pin the release channel, use a private or restricted control plane for real use, and remember a cluster costs money while it exists. (Module 23)

</details>

---

## 11. Scenarios and troubleshooting

<details><summary><b>161. `plan` shows a resource will be destroyed and recreated, but you did not expect that. What do you do?</b></summary>

Stop. Read the line that says `# forces replacement` to see which argument triggered it. Decide if that change is acceptable. If you only renamed it, use a `moved` block. If the argument cannot change in place, plan the replacement (for example create_before_destroy) or revert the change.

</details>

<details><summary><b>162. Someone created a bucket by hand and now you must manage it with Terraform. Steps?</b></summary>

Write the resource block, add an `import` block (or run `terraform import`), run `plan` and adjust the code until it shows no changes.

</details>

<details><summary><b>163. A teammate changed a firewall in the console. What happens at the next apply?</b></summary>

Terraform detects the drift and plans to put it back to match the code. If the change is wanted, update the code first.

</details>

<details><summary><b>164. You renamed a resource in code. How do you avoid destroying it?</b></summary>

Add a `moved { from = old address  to = new address }` block, or use `terraform state mv`.

</details>

<details><summary><b>165. `terraform apply` failed half way. What state are you in?</b></summary>

Resources that were created are saved in state. Fix the error and run `apply` again. Terraform continues from where it left off. Do not delete state.

</details>

<details><summary><b>166. You get "Error acquiring the state lock". What do you do?</b></summary>

Check whether another run is active (CI or a teammate). If not, the lock is stale. Use `terraform force-unlock LOCK_ID`.

</details>

<details><summary><b>167. You get "Error 403: ... has not been used in project ... or it is disabled". Meaning?</b></summary>

The API for that service is not enabled. Enable it (`gcloud services enable ...`), wait a minute and retry.

</details>

<details><summary><b>168. "Provider produced inconsistent result after apply." What is it?</b></summary>

A provider bug or a value that changed unexpectedly. Retry, update the provider version, and report the issue if it persists.

</details>

<details><summary><b>169. A change is stuck in a "dependency cycle" error. How do you fix it?</b></summary>

Two things depend on each other. Break the loop: move shared data to a third resource, remove a needless reference or `depends_on`, or split the resource.

</details>

<details><summary><b>170. You must delete a resource from Terraform but keep it in the cloud. How?</b></summary>

`terraform state rm ADDRESS` (or a `removed` block with `destroy = false`), then remove the code.

</details>

<details><summary><b>171. How would you roll back a bad Terraform change?</b></summary>

Revert the code in git and apply the previous version. Terraform changes things back to match. Data loss cannot always be undone, so protect stateful resources with backups and `prevent_destroy`.

</details>

<details><summary><b>172. How do you apply changes to 20 similar resources without copy-paste?</b></summary>

Use `for_each` over a map, or a module with `for_each`.

</details>

<details><summary><b>173. How would you manage dev, staging and prod?</b></summary>

Shared modules, separate folders (or workspaces) per environment, separate state and backends, different variable files, and stricter approval for prod.

</details>

<details><summary><b>174. How do you stop two engineers from applying at once?</b></summary>

Remote state with locking, plus a CI pipeline using `concurrency` so only one apply runs.

</details>

<details><summary><b>175. A `plan` takes very long. How can you speed it up?</b></summary>

Split a huge state into smaller ones, use `-target` only for debugging, raise `-parallelism` carefully, and avoid data sources that call slow APIs on every run.

</details>

<details><summary><b>176. How do you test a module before using it in prod?</b></summary>

`validate`, `terraform test` with `plan` or `apply` in a sandbox project, lint with tflint, scan with checkov, and apply to a dev environment first.

</details>

<details><summary><b>177. How do you upgrade Terraform itself safely?</b></summary>

Read the upgrade notes, change `required_version`, run `init` and `plan` on a non-prod environment, check for no unexpected changes, then roll out. State format upgrades are one-way, so back up state first.

</details>

<details><summary><b>178. A secret appeared in the plan output in CI. What now?</b></summary>

Rotate the secret. Mark the variable and output `sensitive`, fix the source so it is not echoed, and restrict who can read CI logs.

</details>

<details><summary><b>179. What would you check in a code review of Terraform?</b></summary>

The plan (especially destroys and replacements), version pins, naming and labels, least-privilege IAM, no secrets, no `0.0.0.0/0`, variable descriptions, and tests passing.

</details>

<details><summary><b>180. What is your cleanup routine after learning exercises?</b></summary>

Run `terraform destroy`, confirm in the console or with `gcloud` that nothing is left, and delete local `.terraform` and state files you do not need.

</details>

---

## 🧪 Hands-on

Practise by **explaining** instead of reading:

1. Pick any 10 questions. Cover the answer and say it out loud in your own words.
2. Pick 3 scenario questions (section 11). Reproduce each in a sandbox: rename a resource with a `moved` block, import a bucket, cause and fix a drift.
3. Explain the dependency graph of module 27 on a whiteboard without looking.

✅ You should be able to answer each in two or three plain sentences.

## ⚠️ Common mistakes

- **Learning commands without understanding state.** Most hard questions are about state.
- **Saying "I would just `-auto-approve`".** Interviewers want to hear that you review the plan.
- **Mixing up `count` and `for_each` consequences.**
- **Not knowing what you would do if something goes wrong.** Talk about backups, locks and rollbacks.
- **Memorising version-specific facts.** Features change. Know the idea and where to check the docs.

## ✅ Check yourself

1. Can you explain the difference between `plan`, `apply` and `refresh-only` in one breath?
2. Can you explain why state exists and why it is sensitive?
3. Can you name three ways to avoid putting secrets in code?
4. Can you explain how CI logs in to GCP without a key?
5. Can you describe a safe way to rename a resource?

<details>
<summary>Answers</summary>

1. `plan` previews changes. `apply` performs them. `refresh-only` compares state to reality and only updates the record.
2. State maps code to real resources so Terraform knows what it manages. It is sensitive because it can hold secret values in plain text.
3. Secret manager, `TF_VAR_` environment variables from a secure store, `sensitive` variables, ephemeral values, and encrypted remote state.
4. Workload Identity Federation: a short-lived OIDC token from the CI system is exchanged for access to a service account.
5. Add a `moved` block (or `terraform state mv`), run `plan` to confirm "no changes", then apply.

</details>

## 📚 Official docs

- [Terraform language documentation](https://developer.hashicorp.com/terraform/language)
- [Terraform CLI documentation](https://developer.hashicorp.com/terraform/cli)
- [Terraform state](https://developer.hashicorp.com/terraform/language/state)
- [Modules](https://developer.hashicorp.com/terraform/language/modules)
- [Google provider on the registry](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
