# Terraform State Explained  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **library catalogue**. The shelves hold the real books. The catalogue is a notebook that says "Book A is on shelf 3, Book B is on shelf 7". When you ask "is Book A in the library?", the librarian checks the notebook first. She does not walk every shelf.

| Analogy | Terraform term |
|---|---|
| The real books on shelves | **Real resources** (a file, a server, a bucket) |
| Your wish list of books | **Your `.tf` configuration** |
| The catalogue notebook | **State file** (`terraform.tfstate`) |
| Checking the shelves to fix the notebook | **Refresh** |
| Comparing wish list to notebook | **`terraform plan`** |

> 💡 **Where the analogy breaks:** a library catalogue holds only titles. A Terraform state file can also hold **secret values** (passwords, keys). Treat it like a safe, not like a public notice board.

## 🤔 Why do we need this?

Imagine Terraform had no memory:

- You run `apply` twice. Terraform cannot tell it already made your server, so it makes a **second** one.
- You rename a resource in code. Terraform cannot tell the old one is "the same thing", so it may delete and rebuild it.
- You remove a resource from code. Terraform has no record that it ever created it, so it **never deletes it**. It is now an orphan costing money.
- Terraform would have to scan your whole cloud account on every run to find out what is yours. That is slow and unsafe.

State is the memory that fixes all of this.

## ⚡ In one minute

- **State** is a file (`terraform.tfstate`, JSON) that records what Terraform built and the details of each thing.
- Terraform compares **three things**: your code (what you want), the state (what it remembers) and the real world (what exists).
- By default state is a **local file** next to your code. Teams use a **remote backend** instead (module 14).
- State can contain **secrets in plain text**. Never commit it to Git.
- Never edit the state file by hand. Use `terraform state ...` commands (module 12).
- If state is lost, Terraform forgets everything and will try to create it all again.

## 🧱 What you will build

```text
random_pet.name  ──►  local_file.note  (note.txt)
   (a random name)       (uses the name)
        │                     │
        └─────── both are recorded in terraform.tfstate ───────┘
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| State | Terraform's notebook of what it manages |
| Backend | Where the state is stored (local disk, cloud bucket) |
| Drift | The real world changed and no longer matches the state |
| Refresh | Terraform checks the real world and updates its notebook |
| Lock | A "do not disturb" sign so two people cannot change state at once |
| Serial | A counter in the state that goes up on every change |

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- This module uses only the `random` and `local` providers. **It is free** and needs no cloud account.
- Work inside the `11-state-explained` folder.

---

# What does the state file look like?

After an apply, Terraform writes `terraform.tfstate`. It looks roughly like this (shortened):

```json
{
  "version": 4,
  "terraform_version": "1.15.8",
  "serial": 3,
  "lineage": "a1b2c3d4-...",
  "outputs": { "pet_name": { "value": "calm-otter", "type": "string" } },
  "resources": [
    {
      "mode": "managed",
      "type": "random_pet",
      "name": "name",
      "provider": "provider[\"registry.terraform.io/hashicorp/random\"]",
      "instances": [ { "attributes": { "id": "calm-otter", "length": 2 } } ]
    }
  ]
}
```

What each key means:

- `version` is the state file format, not your Terraform version.
- `serial` goes up by one every time state changes. Terraform uses it to spot stale copies.
- `lineage` is a random ID created once. It stops you mixing up two unrelated states.
- `outputs` holds your output values.
- `resources` lists every resource with **all its attributes**. This is the part that may contain secrets.

---

# The three-way comparison

```text
   your .tf code         state file          real world
   (what you WANT)   (what Terraform     (what really EXISTS)
                        REMEMBERS)
          \                 |                 /
           \                |                /
            └──────►  terraform plan  ◄──────┘
                            │
                            ▼
                  create / change / destroy
```

When you run `terraform plan`:

1. Terraform **refreshes**: it asks the provider "what does this thing look like right now?" and updates the in-memory state.
2. It **compares** the refreshed state with your code.
3. It prints the difference as a plan.

Because of step 1, if someone changes a resource by hand (drift), the plan shows Terraform wants to put it back.

---

# Local state and the lock file

```text
11-state-explained/
├── main.tf
├── terraform.tfstate          <- the notebook (created by apply)
├── terraform.tfstate.backup   <- the previous notebook (created on changes)
└── .terraform.lock.hcl        <- provider versions (commit this one!)
```

- `terraform.tfstate.backup` is a safety copy of the state *before* the last change.
- `.terraform.lock.hcl` is **not** state. It pins provider versions. Commit it.

## .gitignore for state

This folder has a `.gitignore` with these lines:

```text
*.tfstate
*.tfstate.*
.terraform/
```

> 🔐 **Why?** State holds real values, sometimes secrets. Once a secret is in Git history, it is very hard to remove.

---

# Why local state is not enough for teams

| Problem | What goes wrong |
|---|---|
| Only on your laptop | Teammates cannot see it. They create duplicates. |
| No locking | Two people apply at once and corrupt the state. |
| No history | You cannot roll back a bad change. |
| On a laptop disk | Laptop dies, state is gone. |

The fix is a **remote backend** with locking and versioning. You will do this in module 14.

---

# Reading state safely

Four read-only commands you can use any time:

```bash
terraform show          # print the whole state in a readable way
terraform state list    # list the resources Terraform tracks
terraform state show random_pet.name   # details of one resource
terraform output        # print the outputs
```

Read-only means they do not change anything. Use them freely.

---

## 🧪 Hands-on

**1. Go to the folder and initialise.**

```bash
cd terraform-tutorial/11-state-explained
terraform init
```

✅ You should see: `Terraform has been successfully initialized!`

**2. Check there is no state yet.**

```bash
ls
```

✅ You should see only `main.tf` (and `.terraform` folders). No `terraform.tfstate`.

**3. Apply.**

```bash
terraform apply
```

Type `yes` when asked.

✅ You should see: `Apply complete! Resources: 2 added` and an output like `pet_name = "calm-otter"`. Your name will differ.

**4. Look at the files that appeared.**

```bash
ls
cat note.txt
```

✅ You should see `terraform.tfstate` and `note.txt` containing `Hello from calm-otter`.

**5. Read the state.**

```bash
terraform state list
terraform state show random_pet.name
```

✅ You should see `local_file.note` and `random_pet.name` listed, then the pet's attributes (`id`, `length`, `separator`).

**6. Prove the state is the memory: run plan again.**

```bash
terraform plan
```

✅ You should see: `No changes. Your infrastructure matches the configuration.`

> **What just happened?** Terraform looked at your code, looked at its state notebook, and refreshed the real file. All three agreed, so there was nothing to do. It did **not** make a new random name because the state remembers the first one.

**7. Create drift on purpose.** Change the file by hand:

```bash
echo "someone edited me" > note.txt
terraform plan
```

✅ You should see `local_file.note` marked for replacement (`-/+`) because the real file no longer matches the content in your code.

> **What just happened?** Refresh noticed the real file differs from the state. Terraform wants to put it back. This is **drift** detection.

**8. Fix the drift.**

```bash
terraform apply
cat note.txt
```

✅ You should see the file back to `Hello from calm-otter`.

**9. Try the "lost state" experiment.** Move the state away:

```bash
mv terraform.tfstate terraform.tfstate.moved
terraform plan
```

✅ You should see `Plan: 2 to add`. Terraform has forgotten everything and wants to create it all again, and the new pet name would be different.

**10. Put it back.**

```bash
mv terraform.tfstate.moved terraform.tfstate
terraform plan
```

✅ You should see `No changes.` again.

> **What just happened?** Without the state file, Terraform has no idea the resources exist. This is why losing state is a big problem, and why teams keep state in a safe remote place.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`.

✅ You should see `Destroy complete! Resources: 2 destroyed.` Then you can remove leftovers:

```bash
rm -f terraform.tfstate terraform.tfstate.backup note.txt
```

## ⚠️ Common mistakes

- **Committing `terraform.tfstate` to Git.** It can leak secrets. Add it to `.gitignore` from day one.
- **Editing the state file by hand.** One typo can corrupt it. Use `terraform state` commands.
- **Deleting state "to start fresh".** Terraform forgets resources, and the real ones stay behind and keep costing money.
- **Sharing a local state file by email or chat.** Use a remote backend (module 14).
- **Thinking `.terraform.lock.hcl` is state.** It is not. It pins provider versions and should be committed.
- **Changing things by hand in the console.** That creates drift and the next apply may undo your change.

## ✅ Check yourself

1. In one sentence, what is the state file for?
2. What three things does `terraform plan` compare?
3. Why should `terraform.tfstate` never be committed to Git?
4. You delete `terraform.tfstate` but the resources still exist. What will `terraform plan` say?
5. What is drift?
6. Why is local state a poor choice for a team?

<details>
<summary>Answers</summary>

1. It is Terraform's memory of which real resources it created and what they look like.
2. Your code (wanted), the state (remembered) and the real world (actual, via refresh).
3. It can contain secrets in plain text, and Git history keeps them forever.
4. It will say it wants to create everything, because it has forgotten the resources exist.
5. When the real resource has been changed outside Terraform, so it no longer matches state or code.
6. Others cannot see it, nothing stops two people applying at once, and there is no history or backup.

</details>

## 📚 Official docs

- [State](https://developer.hashicorp.com/terraform/language/state)
- [Purpose of state](https://developer.hashicorp.com/terraform/language/state/purpose)
- [Sensitive data in state](https://developer.hashicorp.com/terraform/language/state/sensitive-data)
- [terraform show](https://developer.hashicorp.com/terraform/cli/commands/show)
- [random provider](https://registry.terraform.io/providers/hashicorp/random/latest/docs)
- [local provider](https://registry.terraform.io/providers/hashicorp/local/latest/docs)

**Next:** [12 – State commands, import and moved](../12-state-commands-import-and-moved/Readme.md)
