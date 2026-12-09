# The Core Workflow: init, plan, apply, destroy  🏗️

Four commands do 90 percent of daily Terraform work. In this module you run each one, learn to **read a plan**, and see what Terraform does when you change or remove things.

## 🧠 The big idea (real-world analogy)

Think of **renovating a house with a builder and a blueprint**.

- `init` = the builder collects tools and materials.
- `plan` = the builder walks the house and tells you "I will knock down this wall, add this window". Nothing is touched yet.
- `apply` = you say "go", and the work happens.
- `destroy` = demolish what the builder built.

| Renovation | Terraform |
|---|---|
| Collect tools | `terraform init` |
| Walk-through and quote | `terraform plan` |
| "Go ahead" | `terraform apply` |
| Demolition | `terraform destroy` |
| Builder's work log | State file |

> ⚠️ **Where the analogy breaks:** a builder quotes once and you may forget. Terraform can **save the plan to a file** and apply exactly that plan later, so what you reviewed is what happens.

## 🤔 Why do we need this?

Cloud mistakes cost money and can delete data. The workflow gives you **a safe pause button**: you always see the changes before they happen. Without `plan`, every change would be a leap of faith.

## ⚡ In one minute

- `terraform init` downloads providers and prepares the folder. Run it once per folder (and when providers change).
- `terraform plan` shows what *would* change. It changes nothing.
- `terraform apply` shows the plan, asks `yes`, then does it.
- `terraform destroy` removes everything this config built.
- Plan symbols: `+` create, `-` destroy, `~` change in place, `-/+` replace (destroy then create).
- Save a plan with `-out=tfplan` and apply it with `terraform apply tfplan`.

## 🧱 What you will build

Two small files, then change one, then remove them.

```
  init ─► plan ─► apply ─► (edit code) ─► plan ─► apply ─► destroy
```

**Time: 30 min | Cost: free**

## 📖 Words you'll see

- **Plan:** the list of changes Terraform intends to make.
- **Apply:** carrying out the plan.
- **In-place update:** changing a thing without removing it (`~`).
- **Replace:** destroy and re-create (`-/+`), needed when a setting cannot change in place.
- **Drift:** the real world no longer matches your code or state.
- **Plan file:** a saved plan, such as `tfplan`.
- **Lock file:** `.terraform.lock.hcl`, records provider versions and checksums.

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- **Cost: free.** Only local files.

## 🧩 Concept 1: `terraform init`

```bash
terraform init
```

What it does:

- Reads your `required_providers`.
- Downloads them into a hidden `.terraform/` folder.
- Writes `.terraform.lock.hcl` to pin exact versions.
- Sets up where state is stored (here: a local file).

Run it again when you add a provider or change a backend. It is safe to repeat.

Useful flag: `terraform init -upgrade` fetches newer provider versions that still fit your constraints.

## 🧩 Concept 2: `terraform plan`

```bash
terraform plan
```

Terraform does this:

1. **Refreshes**: asks the real world "what exists now?"
2. **Compares** with your code.
3. **Prints** the difference.

Reading it:

```
  # local_file.notes will be created
  + resource "local_file" "notes" {
      + content  = "Version 1 of my notes.\n"
      + filename = "./notes.txt"
    }

Plan: 2 to add, 0 to change, 0 to destroy.
```

- `#` line says which resource and what happens.
- `+` lines are values being set.
- The last line is the summary. **Always read it.** A surprise `destroy` count is your alarm bell.

| Symbol | Meaning |
|---|---|
| `+` | create |
| `-` | destroy |
| `~` | update in place |
| `-/+` | destroy then create (replace) |

## 🧩 Concept 3: `terraform apply`

```bash
terraform apply
```

- Prints the plan again.
- Asks: `Do you want to perform these actions?` Only `yes` continues.
- Does the work and updates the state.

Useful flags:

- `-auto-approve` skips the question. Good for CI, risky by hand.
- `-var 'name=value'` sets a variable (module 05).
- `-target=resource` limits to one resource. Use rarely, only when needed.

## 🧩 Concept 4: Save a plan, apply that exact plan

```bash
terraform plan -out=tfplan
terraform apply tfplan
```

- The first line saves the plan.
- The second applies **exactly** that plan with no new question. Useful in teams: one person reviews, then applies the reviewed plan.

> 💡 Plan files can contain sensitive values. Do not commit them. Add `tfplan` to `.gitignore`.

## 🧩 Concept 5: `terraform destroy`

```bash
terraform destroy
```

It is the same as `apply` with "everything removed". It prints the plan with `-` lines and asks for `yes`. In real work, be very careful about **where** you run it.

## 🧩 Concept 6: Files Terraform makes

```
.terraform/              downloaded providers (do not commit)
.terraform.lock.hcl      version lock (DO commit this)
terraform.tfstate        the notebook of what exists (do NOT commit)
terraform.tfstate.backup the previous state
```

Add this to a `.gitignore`:

```
.terraform/
*.tfstate
*.tfstate.*
tfplan
```

Module 11 explains state in detail.

## 🧪 Hands-on

The folder has `main.tf` with two `local_file` resources: `notes` and `todo`.

**1. Enter the folder and initialize.**

```bash
cd terraform-tutorial/03-core-workflow-init-plan-apply-destroy
terraform init
```

✅ You should see `Terraform has been successfully initialized!`, and a new `.terraform/` folder and `.terraform.lock.hcl`.

**2. Plan, and read it.**

```bash
terraform plan
```

✅ You should see `Plan: 2 to add, 0 to change, 0 to destroy.` Both resources have `+`.

**3. Save a plan and apply it.**

```bash
terraform plan -out=tfplan
terraform apply tfplan
```

✅ You should see `Apply complete! Resources: 2 added`. There was no `yes` question, because you reviewed the plan already.

**4. Check the files.**

```bash
cat notes.txt
cat todo.txt
```

✅ `notes.txt` says `Version 1 of my notes.`

**5. Change the code.** Edit `main.tf` and change `Version 1` to `Version 2` in the `notes` resource. Then:

```bash
terraform plan
```

✅ You should see `Plan: 1 to add, 0 to change, 1 to destroy.` with `-/+` on `local_file.notes` (the `local_file` provider replaces the file when content changes). `todo` is not touched.

```bash
terraform apply
```

Type `yes`.

**6. Cause drift on purpose.** Change the real file by hand:

```bash
echo "hacked" > todo.txt
terraform plan
```

✅ You should see Terraform notice the content changed and plan to put it back (`-/+ local_file.todo`).

```bash
terraform apply
```

Type `yes`, then `cat todo.txt` to see it restored.

**7. Remove a resource from code.** Delete the whole `todo` block from `main.tf`, then:

```bash
terraform plan
```

✅ You should see `Plan: 0 to add, 0 to change, 1 to destroy.` for `local_file.todo`.

```bash
terraform apply
```

Type `yes`. `todo.txt` disappears.

**What just happened?** Each `plan` refreshed reality, compared it with your code and showed the difference. Edits to a file's content caused a replace. Manual changes (drift) were detected and reverted. Removing code removed the real thing. Terraform makes the world match the code, in both directions.

## 🧹 Clean up

```bash
terraform destroy
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup tfplan
```

✅ You should see `Destroy complete! Resources: 1 destroyed.`

## ⚠️ Common mistakes

- **Using `-auto-approve` by hand.** You skip your safety net. Use it only in CI with a reviewed plan.
- **Not reading the summary line.** `1 to destroy` can be a database.
- **Running in the wrong folder.** Terraform acts on the folder you are in. Check `pwd` first.
- **Deleting `terraform.tfstate`.** Terraform forgets everything it built, and will try to create duplicates.
- **Ignoring `-/+`.** Replace means downtime or data loss for real resources.
- **Committing `tfplan` or state.** Both can hold secrets.

## ✅ Check yourself

1. Which command changes nothing and only previews?
2. What does `-/+` mean in a plan?
3. Why save a plan with `-out`?
4. What happens if you delete a resource block from your code and apply?
5. Should `.terraform.lock.hcl` be committed to Git?
6. What is drift?

<details>
<summary>Answers</summary>

1. `terraform plan`.
2. The resource is destroyed and created again (replace).
3. So the exact reviewed plan is what gets applied later, with no surprises.
4. Terraform destroys the real resource, because the code no longer asks for it.
5. Yes. It keeps provider versions the same for everyone. State and `.terraform/` should not be committed.
6. When the real world differs from what your code or state says, for example someone edited a resource by hand.

</details>

## 📚 Official docs

- [The core Terraform workflow](https://developer.hashicorp.com/terraform/intro/core-workflow)
- [terraform init](https://developer.hashicorp.com/terraform/cli/commands/init)
- [terraform plan](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [terraform apply](https://developer.hashicorp.com/terraform/cli/commands/apply)
- [terraform destroy](https://developer.hashicorp.com/terraform/cli/commands/destroy)
- [Dependency lock file](https://developer.hashicorp.com/terraform/language/files/dependency-lock)

**Next:** [04 – Providers and resources](../04-providers-and-resources/Readme.md)

