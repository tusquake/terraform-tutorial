# Advanced State Management  🏗️

> State is a database of your infrastructure. This lesson shows how to read it, change it safely, adopt things into it, and bring it back to life when it breaks.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~75 min | **Cost:** free (local only)

---

## 🧠 The big idea (real-world analogy)

Think of a **land registry office**.

- The real land is out in the world: fields, houses, fences.
- The registry holds a **deed** for each plot: owner, boundaries, a reference number.
- If a house is renamed ("12 Oak Street" becomes "12 Oak Road"), the clerk must update the deed. If he instead tears up the old deed and writes a new one, the world thinks the house was demolished and rebuilt.
- If a plot exists but has no deed, the registry does not know it is yours. You must **register** it (import).
- If the registry burns down, you do not lose the land. You lose the **proof of who owns what**. Rebuilding the registry is slow and error-prone.

| Analogy | Terraform term |
|---|---|
| The real plot of land | The real cloud object |
| The deed | A resource entry in state |
| Renaming the street on the deed | `moved` block / `terraform state mv` |
| Removing a deed without bulldozing the house | `removed` block with `destroy = false` / `terraform state rm` |
| Registering an unregistered plot | `import` block / `terraform import` |
| Auditor walks the land and compares to deeds | `plan -refresh-only` (drift detection) |
| Registry fire, restoring from last backup | State recovery |

> 💡 **Where the analogy breaks:** a real registry never contains secrets. Terraform state often does (passwords, private keys, connection strings). Anyone who can read state can often read your secrets.

---

## 🤔 Why does this matter at scale?

What goes wrong in real teams without this knowledge:

- Someone renames a resource in code. `plan` says **destroy and recreate** the production database. Nobody noticed because the diff was "just a rename".
- A module is refactored, and 200 resource addresses change. The team deletes and recreates half the platform in a maintenance window that did not need to exist.
- A bucket is deleted from code **and** from the cloud by mistake, because `rm` from config means "destroy it".
- Someone runs `terraform state rm` against the wrong workspace. Now Terraform has forgotten a live database, and the next `apply` tries to create a second one (and fails on a name clash, or worse, succeeds).
- Resources created by hand in the console are never adopted. Nobody knows who owns them and they drift forever.
- The state file is corrupt after a crashed apply and **nobody knows how to restore it**, because the backend had no versioning.

Careful state skills turn these from outages into routine work.

---

## ⚡ In one minute

- State is one JSON document. Each managed object has an **address** (`local_file.note["a"]`), a provider, and its attributes.
- To change what a resource is **called**, use a **`moved` block**. It is declarative, reviewable, and safe.
- To make Terraform **forget** something without destroying it, use a **`removed` block** with `destroy = false`.
- To **adopt** an existing object, use an **`import` block**. With `-generate-config-out` Terraform even drafts the resource code.
- The old CLI commands `state mv`, `state rm`, `import` still work. They are **imperative**, change state immediately, and are not reviewed in a PR. Prefer the blocks.
- Before any state surgery: **lock, back up, plan before, plan after**.
- Backend **versioning** is your fire insurance.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Address** | The unique name of an instance in state, such as `module.app.local_file.note["a"]`. |
| **Instance** | One real object. A resource with `for_each` has many instances. |
| **Drift** | The real object no longer matches what state remembers. |
| **Orphan** | A real object that exists but is not in any state. |
| **Import** | Writing an existing real object into state. |
| **State surgery** | Editing state with commands instead of by applying config. |
| **Serial** | A number that goes up with every state write. |
| **Lineage** | A random ID that marks "this is the same state history". |
| **Tainted** | A resource marked "must be replaced on next apply". |
| **Backup** | A copy of state Terraform makes before it changes it (`terraform.tfstate.backup` on local state). |

---

## 🛠️ Before you start

This lesson **assumes you already know**:

- What `terraform.tfstate` is for and that it should not be committed.
- `terraform state list` and `terraform state show` at a basic level.
- `for_each` over a set, and the `resource "x" "y"` addressing.
- Plans show `+`, `~`, `-` and `-/+`.

You need Terraform **1.9 or newer**. `import` with `for_each` needs 1.7 or newer. `removed` needs 1.7 or newer.

**Cost:** free. We use `random` and `local` providers. The state lives in this folder.

The code in this folder (`main.tf`) makes one `random_pet` and two note files with `for_each`. A second file, `refactor.tf.example`, holds the blocks you will copy in during the hands-on.

---

## 1. What is inside a state file

Open the state after an apply. The top level looks like this:

```json
{
  "version": 4,
  "terraform_version": "1.15.8",
  "serial": 3,
  "lineage": "6f0c0d1a-....",
  "outputs": {
    "pet_name": { "value": "wise-owl", "type": "string" }
  },
  "resources": [ ... ],
  "check_results": null
}
```

One entry in `resources` looks like this (shortened):

```json
{
  "mode": "managed",
  "type": "local_file",
  "name": "note",
  "provider": "provider[\"registry.terraform.io/hashicorp/local\"]",
  "instances": [
    {
      "index_key": "a",
      "schema_version": 0,
      "attributes": { "filename": "./out/note-a.txt", "content": "..." },
      "sensitive_attributes": [],
      "dependencies": ["random_pet.name"]
    }
  ]
}
```

Line by line:

- **`mode`**: `managed` (a `resource` block) or `data` (a `data` block). Data sources live in state too.
- **`type` and `name`**: the first two labels of the block.
- **`provider`**: which provider **configuration** manages it. This matters when you use aliases (lesson 08).
- **`index_key`**: the `for_each` key or `count` index. A resource with no `for_each` has no key.
- **`schema_version`**: the provider's schema number for this resource. On load, Terraform calls `UpgradeResourceState` if the stored version is older.
- **`attributes`**: everything the provider returned, **including values you never wrote**, like IDs.
- **`sensitive_attributes`**: paths marked sensitive. Marking hides them in CLI output but **does not remove them** from the file. They are stored in plain text.
- **`dependencies`**: used to order destroys when the config for a resource is already gone.

> 🔎 **Read state with commands, not by hand.** `terraform state list`, `terraform state show ADDRESS`, `terraform show -json`, and `terraform output`. Treat the raw file as an internal format. The `version` field can change between major releases.

### The two safety numbers

- **Serial** goes up on every write. If you try to push a state with a **lower serial** than the one in the backend, Terraform refuses.
- **Lineage** identifies the history. Pushing a state with a **different lineage** is refused.

Together they stop you from pasting an old file over a new one. You can override both with `-force`. Do that only when you know exactly why.

---

## 2. The state commands (the imperative toolbox)

These commands work on the state directly. They do not call cloud APIs (except `import`, which reads the real object).

| Command | What it does | Danger |
|---|---|---|
| `terraform state list [ADDR]` | Lists addresses. | None. |
| `terraform state show ADDR` | Shows one instance's attributes. | Prints sensitive values in plain text. |
| `terraform state pull` | Prints the current state JSON to stdout. | Contains secrets. |
| `terraform state push FILE` | Uploads a state file to the backend. | Can overwrite good state. |
| `terraform state mv SRC DEST` | Renames or moves an address in state. | Changes state immediately, no review. |
| `terraform state rm ADDR` | Removes an instance from state **without** destroying it. | Creates an orphan. |
| `terraform state replace-provider A B` | Rewrites which provider owns entries. | Used for source migrations. |
| `terraform force-unlock ID` | Removes a stuck lock. | Can corrupt state if another run is live. |

### `state mv` examples

Rename a resource:

```bash
terraform state mv random_pet.name random_pet.label
```

Move into a module:

```bash
terraform state mv local_file.note module.notes.local_file.note
```

Rehearse first with `-dry-run`:

```bash
terraform state mv -dry-run random_pet.name random_pet.label
```

Move to a **different state** (splitting a stack, lesson 19):

```bash
terraform state mv -state-out=../other/terraform.tfstate local_file.note local_file.note
```

Every state command that writes creates a **backup** first (`terraform.tfstate.<timestamp>.backup` for local state). On a remote backend, your backup is **bucket versioning**.

### Why prefer blocks over commands?

| | CLI commands | Config blocks |
|---|---|---|
| Reviewed in a PR | No | Yes |
| Works in CI where nobody types commands | Awkward | Yes |
| Same result for every teammate and every environment | No, each state needs the command | Yes, applies in dev, staging and prod automatically |
| Shows in `plan` before it happens | Not by default | Yes |
| Can be forgotten | Yes | No, it is in the code |

So the modern rule is: **use `moved`, `removed` and `import` blocks. Keep the CLI for emergencies.**

---

## 3. `moved` blocks: rename without destroying

You rename a resource in code. Terraform sees "old address is gone, new address is new" and plans a destroy plus a create. A `moved` block tells it these are the same object.

```hcl
moved {
  from = random_pet.name
  to   = random_pet.label
}

resource "random_pet" "label" {   # was "name"
  length = 2
}
```

Line by line:

- `from` is the **old address** (as found in state).
- `to` is the **new address** (as found in config).
- During plan, Terraform sees a state entry at `from` and no config at `from`, plus config at `to`. It **moves** the entry in state and then plans normally.

The plan shows it like this:

```
  # random_pet.name has moved to random_pet.label
    resource "random_pet" "label" {
        id = "wise-owl"
        # (2 unchanged attributes hidden)
    }

Plan: 0 to add, 0 to change, 0 to destroy.
```

### What `moved` can do

| Change | Example |
|---|---|
| Rename a resource | `random_pet.name` → `random_pet.label` |
| Change the **key** of an instance | `local_file.note["a"]` → `local_file.note["alpha"]` |
| Add or remove `count`/`for_each` | `local_file.x` → `local_file.x[0]` |
| Move into a module | `local_file.x` → `module.m.local_file.x` |
| Rename a module call | `module.old` → `module.new` |
| Move between module instances | `module.m["a"]` → `module.m["b"]` |

You **cannot** move between different resource **types** with `moved` in general (a `google_compute_instance` is not a `google_compute_instance_v2`). A few providers support specific type moves. Check the provider docs.

### Rules for keeping `moved` blocks

- Keep them **at least until every state** that uses the code has applied them (dev, staging, prod, and any teammate's workspaces).
- For a **shared module** used by other teams, keep them essentially forever. You do not know who has not upgraded yet.
- You can chain them: `a → b`, then later `b → c`. Keep both blocks so any old state still finds its way.
- Never reuse a `from` address for a new, different resource while the `moved` block exists.

---

## 4. `removed` blocks: forget without destroying

When you delete a `resource` block, the next apply **destroys the real object**. Sometimes you want Terraform to stop managing something but leave it alone (handing it to another team, or splitting a stack).

```hcl
removed {
  from = local_file.note["b"]

  lifecycle {
    destroy = false
  }
}
```

Line by line:

- `from` is the address to drop. The matching `resource` block must already be **deleted** from your code.
- `destroy = false` means "remove from state only".
- With `destroy = true` (the default behaviour of simply deleting the resource), the real object is destroyed.

Plan shows:

```
  # local_file.note["b"] will no longer be managed by Terraform, but will not be destroyed
  # (destroy = false is set in the configuration)
  . resource "local_file" "note" { ... }
```

> 🔔 `removed` replaces the old `terraform state rm` for almost every case. It is reviewed, it is repeatable on every environment, and the code says **why**.

You can also use `removed` for a whole module: `from = module.legacy`.

---

## 5. `import` blocks: adopt what already exists

Someone created a bucket in the console. You want Terraform to manage it **without** re-creating it.

### The old way

```bash
terraform import random_integer.adopted "42,1,100"
```

Problems: it writes state immediately, nobody reviews it, and you must write the resource code **first** by hand.

### The block way (1.5+)

```hcl
import {
  to = random_integer.adopted
  id = "42,1,100"
}

resource "random_integer" "adopted" {
  min = 1
  max = 100
}
```

- `to` is the address you want in state.
- `id` is the **provider-defined import ID**. Every resource has its own format, found at the bottom of its docs page under "Import". (For `random_integer` it is `result,min,max`. For a Google bucket it is the bucket name or `project/bucket`.)
- Plan now says `Plan: 1 to import, ...`. Apply writes it to state.

After the import has been applied you can **delete the import block**. It is a one-time action. (Keeping it is harmless but noisy.)

### Import with `for_each` (1.7+)

Adopt many things at once:

```hcl
locals {
  adopt = {
    one = "7,1,100"
    two = "9,1,100"
  }
}

import {
  for_each = local.adopt
  to       = random_integer.many[each.key]
  id       = each.value
}

resource "random_integer" "many" {
  for_each = local.adopt
  min      = 1
  max      = 100
}
```

`each.key` and `each.value` are available inside the `import` block. This is how you do **brownfield import at scale**: generate the map from an inventory export (a script that lists buckets, for example) and let Terraform import them all in one plan.

### Generate the code for you

Writing 80 resource blocks by hand is slow. Let Terraform draft them:

```bash
terraform plan -generate-config-out=generated.tf
```

Terraform reads each imported object and writes a `resource` block with all attributes it found. Real output for the integer above:

```hcl
# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform from "42,1,100"
resource "random_integer" "adopted" {
  keepers = null
  max     = 100
  min     = 1
  seed    = null
}
```

Rules and warnings:

- The target file **must not already exist**.
- It is a **first draft**. Generated code often includes read-only or default values that some providers reject, or has lots of `null`. Review, trim, then move it into your real files.
- It works best when you give it a simple, flat resource. Resources with complex nested blocks can need manual cleanup.
- Config generation only works for **resources**, not modules.
- Always run a second `plan` after the import applies. You want **"No changes"**. If you see changes, your code differs from reality and the next apply would **modify the real object**.

### Import checklist

1. Find the import ID format in the provider docs.
2. Add the `import` block and the resource (hand-written or generated).
3. Run `plan`. Expect `1 to import` and **zero** changes to the imported object.
4. If it wants changes, adjust your code until the plan is clean (or accept the changes on purpose).
5. Apply. Run `plan` again: expect no changes.
6. Remove the `import` block in a follow-up commit.

---

## 6. Drift: when reality and state disagree

Drift happens when someone changes a thing outside Terraform. Three possible answers:

| You want... | Do this |
|---|---|
| Reality wins (accept their change) | Update your config to match, or `terraform apply -refresh-only` to record it in state, then edit config |
| Config wins (undo their change) | Run a normal `apply`. Terraform changes the real object back |
| Ignore a field forever (autoscaler changes it) | `lifecycle { ignore_changes = [field] }` (lesson 07) |

Use the safe viewer first:

```bash
terraform plan -refresh-only
```

It shows only "Objects have changed outside of Terraform". It proposes no other work. If the changes are fine to accept:

```bash
terraform apply -refresh-only
```

This updates state to match reality and nothing else.

> Why not just `-refresh=false`? That **skips** drift detection entirely. It is for speed, not for safety.

---

## 7. Recovering broken state

This is the section you hope to never need and are glad you read.

### Case A: you made a mistake with a state command

You ran `state rm` on the wrong thing.

1. Stop. Do not run `apply`.
2. Local state: restore from the backup Terraform made. Remote state: restore the previous **object version** in the bucket.
3. Run `plan`. It should look like it did before.

### Case B: the state file is corrupt or truncated

Symptoms: `Error: Failed to load state: ... unexpected end of JSON input` or `state snapshot was created by Terraform vX, which is newer than current version`.

1. **Do not run `init -reconfigure` or `apply`.** Copy the broken file somewhere for later study.
2. Restore the last good version:
   - Local: `terraform.tfstate.backup`.
   - GCS: list versions (`gcloud storage ls -a gs://BUCKET/PREFIX/`), copy the previous generation back.
3. If you restore by file, use `terraform state push restored.tfstate`. If serial is lower than the backend's, Terraform refuses. Because the broken state may have a **higher serial**, you may need `-force`. Say out loud why before you do it.
4. Run `plan`. Compare to what you expect.

### Case C: the state is completely lost (no backup, no versions)

The real infrastructure still exists. Terraform just does not know. A plan would say "create everything", which would fail on name clashes or, worse, create duplicates.

Rebuild:

1. Make a **fresh empty state** (new backend prefix or new local folder).
2. Write `import` blocks for every resource, using `for_each` and generated config if you have many.
3. Plan until it says "N to import, 0 to add, 0 to change, 0 to destroy".
4. Apply. Now you have state again.
5. Hunt for things that **cannot be imported** (some resources have no import support, some secrets cannot be read back). Those you must handle by hand.

This can take days for a large estate. That is the whole argument for **bucket versioning**.

### Case D: state exists but a resource is "stuck" (tainted or half-created)

- `terraform plan -replace=ADDRESS` plans a replacement of one resource. This is the modern form.
- `terraform taint` / `untaint` still exist but are **deprecated** in favour of `-replace`.
- If a create failed half way, the resource may be saved as **tainted**. The next plan will show `-/+` (must be replaced). That is expected.

### The surgery safety protocol

Write this on a sticky note:

1. **Announce** it. One person at a time.
2. **Lock**: do not run with `-lock=false`.
3. **Back up**: `terraform state pull > backup-$(date +%Y%m%d-%H%M).json` (do not commit it, it holds secrets).
4. **Plan before**. Save the output.
5. **Make the change** (preferably with a block, otherwise a command with `-dry-run` first).
6. **Plan after**. It should be "No changes" or exactly the changes you intended.
7. **Write down** what you did in the ticket.

---

## 8. Blast radius: the state decides it

The **blast radius** is "how much can go wrong in one command". State sets it, because one state = one unit of locking, one unit of planning, and one unit of failure.

| State design | Blast radius of a bad apply | Cost |
|---|---|---|
| One state for everything | Entire platform | Simple, but slow plans, constant lock contention |
| One state per environment | One environment | Common starting point |
| One state per layer and environment (network, data, apps) | One layer in one environment | More wiring (lesson 19) |
| One state per service | One service | Many states to operate |

Rule of thumb: **split state by how often things change and by who owns them**, not by resource type. A network that changes twice a year should not share a state with an app that deploys ten times a day.

---

## 🏗️ Architect's view

### Trade-offs: which tool for which job

| Option | Pros | Cons | Choose when |
|---|---|---|---|
| `moved` block | Reviewed, repeatable in every env, shows in plan | Must keep around for old states | Any rename or refactor in code you own |
| `terraform state mv` | Instant, handles cross-state moves with `-state-out` | Unreviewed, per-state manual, easy to forget in other envs | Emergency, or moving between two **different** states |
| `removed` block (`destroy = false`) | Reviewed, safe handover | Resource block must be deleted first | Handing an object to another stack or team |
| `terraform state rm` | Quick | Unreviewed, creates orphans | Emergency only |
| `import` block | Reviewed, plans before it changes anything, supports `for_each` | One-time, needs correct ID | All brownfield adoption |
| `terraform import` CLI | Works everywhere | Writes state immediately, no preview | Old Terraform versions, one-off debugging |
| Edit state JSON by hand | Can fix what nothing else can | Very risky, serial/lineage, format changes | Last resort, only on a pulled copy, then `state push` |

### Failure modes and blast radius

| Failure | Typical cause | Blast radius | Prevention |
|---|---|---|---|
| Surprise destroy after rename | No `moved` block | One resource or a whole module | Always read `plan` for `-/+` and `destroy` on renames |
| Orphan resources and double creation | `state rm` or lost state | Cost, name clashes, security gaps | Prefer `removed`, tag everything |
| Overwritten newer state | `state push -force` of an old file | Everything in that state | Versioning, serial check, no `-force` habit |
| Two applies at once | Missing or disabled lock | Corrupt state | Backend with locking (lesson 03), never `-lock=false` in CI |
| Import changes the object | Code does not match reality | The imported object | Plan must show 0 changes before apply |
| Secrets leaked from a state backup | Backup file in git or a ticket | Credentials | `.gitignore`, short-lived backups, access control |

### Limits and gotchas

- State is read and written **as a whole**. Huge states are slow and make every lock longer.
- `moved` cannot change resource **types** in general.
- `removed` does not delete **real** things unless you say so. If you never wrote `destroy = false`, a plain deletion of a `resource` block still destroys the object. Read the plan.
- Import IDs are **provider-specific**. They are not always the "name" you see in the console.
- Not every resource is importable. Some provider resources have no import support at all. Check the docs.
- Config generation drafts only. Never apply generated code unreviewed on production.

### Security

- State holds secrets in plain text, including values you marked `sensitive`. Control who can read the backend (lesson 03) and encrypt at rest (lesson 09).
- Pulled copies and backups are the same sensitivity as the original. Do not email them or attach them to tickets.
- `state show` and `state pull` print secrets to the terminal and to your shell history of output. Clear the scrollback in shared screens.

### Cost

State work is mostly people time. The expensive mistake is the duplicate: an orphaned database or cluster that keeps running. Tag and label everything (lesson 22) so orphans can be found by a query.

### Anti-patterns

- `state rm` followed by "I'll re-import later".
- Using `-lock=false` to get past a lock.
- Editing the state file by hand on the live backend.
- Letting `moved` blocks live in a module for one release and then deleting them while consumers are still on old versions.
- Keeping `import` blocks forever (they confuse reviewers).
- No versioning on the state bucket.

### What big teams do

- Enforce **backend versioning** and test the restore path once a year.
- Treat any `state` command in a production stack as a change request with a second pair of eyes.
- Ship `moved` blocks **inside** shared modules so every consumer gets the refactor for free.
- Generate import blocks from inventory scripts for brownfield estates, review the first plan together, and run imports through the normal pipeline.
- Alert on drift with a scheduled `plan -refresh-only` (lesson 18).

---

## 🧪 Hands-on

Free, local. Work inside this folder (`02-advanced-state-management`).

### 1. Create state and look at it

```bash
terraform init
terraform apply -auto-approve
terraform state list
terraform state show 'local_file.note["a"]'
terraform state pull | head -20
```

✅ **You should see:** `state list` prints three lines: `local_file.note["a"]`, `local_file.note["b"]` and `random_pet.name`. `state show` prints the attributes of that file. `state pull` prints JSON that starts with `"version": 4` and shows `serial` and `lineage`.

**What just happened?** Apply wrote `terraform.tfstate` in this folder. The quotes around the address matter in a shell, because `[` and `"` are special characters.

### 2. Rename the dangerous way (and see why it is dangerous)

Edit `main.tf`. Change the **resource label** `random_pet.name` to `random_pet.label` in three places: the resource block, the reference inside `local_file.note`, and the output.

```bash
terraform plan
```

✅ **You should see:** `random_pet.label will be created`, `random_pet.name will be destroyed`, and the files marked for replacement because the pet name changes. Something like `Plan: 3 to add, 0 to change, 3 to destroy.`

**What just happened?** Terraform cannot know the rename is the same object. That is exactly the surprise destroy from the "why this matters" section.

### 3. Fix it with a `moved` block

Create a file `moved.tf`:

```hcl
moved {
  from = random_pet.name
  to   = random_pet.label
}
```

```bash
terraform plan
```

✅ **You should see:** `random_pet.name has moved to random_pet.label` and `Plan: 0 to add, 0 to change, 0 to destroy.`

```bash
terraform apply -auto-approve
terraform state list
```

✅ **You should see:** `random_pet.label` in the list and **the same pet name** as before.

**What just happened?** Terraform rewrote the address in state. Nothing real was touched. The `moved.tf` file should stay in version control until all other states have applied it.

### 4. Change a `for_each` key with `moved`

In `main.tf` change `toset(["a", "b"])` to `toset(["alpha", "b"])`. Add to `moved.tf`:

```hcl
moved {
  from = local_file.note["a"]
  to   = local_file.note["alpha"]
}
```

```bash
terraform plan
```

✅ **You should see:** `local_file.note["a"] has moved to local_file.note["alpha"]`, and an **update in place (`~`)** for that file, because its content text uses `each.key` (`note a` becomes `note alpha`). Confirm there is no `-/+` replacement.

```bash
terraform apply -auto-approve
```

**What just happened?** The key changed, so the address changed. Without `moved`, you would have had a destroy of `["a"]` and a create of `["alpha"]`. With real cloud resources (a VM, a database) that difference is an outage.

### 5. Forget without destroying: `removed`

Delete `"b"` from the set in `main.tf` (so it is `toset(["alpha"])`). Add to `moved.tf` (or a new file `removed.tf`):

```hcl
removed {
  from = local_file.note["b"]

  lifecycle {
    destroy = false
  }
}
```

```bash
terraform plan
terraform apply -auto-approve
terraform state list
ls out/
```

✅ **You should see:** a plan saying `local_file.note["b"] will no longer be managed by Terraform, but will not be destroyed`. After apply, `state list` no longer has `["b"]`, but `out/note-b.txt` **is still on disk**.

**What just happened?** The object left Terraform's care but still exists in the world. That is an **orphan on purpose**: you chose it. Without the `removed` block you would have destroyed the file.

### 6. Adopt with `import` and generate code

Create `import.tf`:

```hcl
import {
  to = random_integer.adopted
  id = "42,1,100"
}
```

```bash
terraform plan -generate-config-out=generated.tf
cat generated.tf
```

✅ **You should see:** `Plan: 1 to import, ...` and a new `generated.tf` containing `resource "random_integer" "adopted"` with `min = 1` and `max = 100`.

Now move the generated resource into `main.tf` (or keep the file), then:

```bash
terraform apply -auto-approve
terraform state show random_integer.adopted
terraform plan
```

✅ **You should see:** `result = 42` in `state show`, and the final plan says `No changes.`

**What just happened?** Terraform created no new random number. It **read** the identity `42,1,100` and recorded it as an existing object. That is how a real bucket or VM is adopted.

### 7. Import many with `for_each`

Replace `import.tf` with the `for_each` version from section 5 (the `adopt` map with `one` and `two`), including the `random_integer.many` resource. Then:

```bash
terraform plan
```

✅ **You should see:** `Plan: 2 to import, 0 to add, 0 to change, 0 to destroy.` (the first import is already applied and the old block can be deleted).

Apply it, then remove `import.tf`'s import blocks and confirm `terraform plan` says `No changes.`

### 8. Lose the state, then recover it

```bash
cp terraform.tfstate saved.tfstate
mv terraform.tfstate lost.tfstate
terraform plan
```

✅ **You should see:** `Plan: ... to add` for every resource. Terraform believes nothing exists. (It would recreate the pet, and rewrite files with a new random name.)

Now restore it:

```bash
mv lost.tfstate terraform.tfstate
terraform plan
```

✅ **You should see:** `No changes.`

**What just happened?** State is the only link between code and reality. Without it, Terraform behaves as if the world is empty. For a remote backend, bucket versioning does this restore for you.

### 9. Corrupt the state, then restore from backup

```bash
head -c 200 terraform.tfstate > broken.tfstate
cp terraform.tfstate good.tfstate
cp broken.tfstate terraform.tfstate
terraform plan
```

✅ **You should see:** an error such as `Failed to load state: ... unexpected end of JSON input`.

```bash
cp good.tfstate terraform.tfstate
terraform plan
```

✅ **You should see:** `No changes.` again.

**What just happened?** A bad state stops Terraform from doing anything. That is a good thing (it refuses to guess). In production you restore the previous object version in the bucket instead of copying a file.

### 10. Practise drift handling

Change a file outside Terraform:

```bash
echo "edited by hand" > out/note-alpha.txt
terraform plan -refresh-only
```

✅ **You should see:** `Objects have changed outside of Terraform`, and a proposed state change for `local_file.note["alpha"]`. (The local provider checks the file's content hash.)

```bash
terraform plan
```

✅ **You should see:** an update that restores the original content (config wins).

Pick either: `terraform apply -refresh-only` to accept the change into state, or `terraform apply` to undo it.

---

## 🧹 Clean up

```bash
terraform destroy -auto-approve
rm -f moved.tf import.tf removed.tf generated.tf saved.tfstate good.tfstate broken.tfstate lost.tfstate
rm -rf out .terraform .terraform.lock.hcl terraform.tfstate*
```

The orphaned `out/note-b.txt` file is deleted by `rm -rf out`. In a real environment you would have to find and delete the orphan yourself, which is the point.

---

## ⚠️ Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Renaming a resource without `moved` | Destroy and create | Add a `moved` block, check the plan |
| Deleting a resource block and expecting it to stay | Real object destroyed | Use `removed` with `destroy = false` |
| Applying imported code without a clean plan | Real object gets modified | Plan must show no changes first |
| Using the wrong import ID format | `Cannot import non-existent remote object` | Check "Import" at the bottom of the resource doc page |
| Generated config file already exists | Error | Pick a new file name |
| Deleting `moved` blocks too soon | Other states plan a destroy | Keep them until all states have applied |
| `state push -force` of an old file | Overwrites newer history | Prefer restoring a bucket version, understand serial/lineage first |
| Pasting `state pull` output into a chat or ticket | Secret leak | Never share state, share the plan structure only |
| Running `state rm` without a backup | No way back | Pull a backup, or rely on versioning |

---

## ✅ Check yourself

**1. You renamed `google_storage_bucket.logs` to `google_storage_bucket.audit_logs` and the plan says destroy and create. What do you add?**
<details><summary>Answer</summary>A <code>moved</code> block with <code>from = google_storage_bucket.logs</code> and <code>to = google_storage_bucket.audit_logs</code>. Then re-run plan and confirm it shows "has moved" and no destroy.</details>

**2. What is the difference between `terraform state rm X` and a `removed` block with `destroy = false`?**
<details><summary>Answer</summary>Both make Terraform forget X without destroying it. <code>state rm</code> is an immediate, unreviewed change to one state. The <code>removed</code> block is code: it is reviewed in a PR, shows up in plan, and applies the same way in every environment.</details>

**3. After applying an `import` block, what should `terraform plan` show, and what if it shows changes?**
<details><summary>Answer</summary>It should show "No changes". If it shows changes, your resource code does not match the real object, and the next apply would modify the real thing. Fix the code (or decide deliberately to accept the changes).</details>

**4. A teammate changed a firewall rule in the console. How do you see it without proposing any other changes, and how do you accept it?**
<details><summary>Answer</summary><code>terraform plan -refresh-only</code> shows the drift only. To accept it into state, <code>terraform apply -refresh-only</code>, then update the config so it matches. To undo it instead, run a normal apply.</details>

**5. (Architect) Your organisation has 400 buckets created by hand. Design a safe approach to adopt them into Terraform.**
<details><summary>Answer</summary>Export an inventory (name, project, settings) with a script. Generate a map and use <code>import</code> blocks with <code>for_each</code>, plus <code>-generate-config-out</code> to get a draft. Review and simplify into a module with a few inputs (do not keep 400 raw resource blocks). Run plan until there are 0 changes to existing buckets. Apply in batches per team or project to limit blast radius. Remove import blocks afterwards. Add labels, and add a policy check so new buckets cannot be created outside Terraform.</details>

**6. (Architect) The production state bucket was emptied by mistake. What is your recovery plan and what would have made it trivial?**
<details><summary>Answer</summary>If the bucket had object versioning (or soft delete), restore the latest generation of each state object, check serial and lineage, then <code>plan</code> to confirm no changes. If not, rebuild state with import blocks per stack, stack by stack, starting with the foundation layers, and stop applying anywhere until plans are clean. What would have made it trivial: versioning and soft delete, deletion protection on the bucket, tight IAM so few identities can delete state, and periodic restore drills.</details>

---

## 🎤 Interview questions

**Q1. What is the difference between `moved`, `removed` and `import` blocks?**
<details><summary>Answer</summary><code>moved</code> changes the address of something Terraform already manages. <code>removed</code> stops managing something (optionally leaving the real object). <code>import</code> starts managing something that already exists. All three are declarative, reviewable and visible in plan.</details>

**Q2. How would you refactor 100 resources into a module without downtime?**
<details><summary>Answer</summary>Create the module with the same resources, call it from root, and add <code>moved</code> blocks mapping each old address to <code>module.name.resource</code>. Plan must show only "has moved" and no creates or destroys. Roll through environments in order. Keep the blocks until every state has applied them.</details>

**Q3. When would you still use `terraform state mv`?**
<details><summary>Answer</summary>When moving a resource between two different state files (splitting or merging stacks, with <code>-state-out</code>), or in an emergency where a block-based change is not possible. Always dry-run first and take a backup.</details>

**Q4. State is lost. Real infrastructure exists. What do you do?**
<details><summary>Answer</summary>First try to restore: bucket versioning, soft delete, a pulled backup. If truly gone, start a fresh state and import everything with import blocks (using for_each and config generation), plan until there are zero adds, changes and destroys, then apply. Some resources cannot be imported and need hand handling.</details>

**Q5. What are state serial and lineage for?**
<details><summary>Answer</summary>They protect against overwriting. Lineage is a unique ID for a state history. Serial is a counter incremented on each write. A push with a different lineage or a lower serial is refused unless forced.</details>

**Q6. Does marking a value `sensitive` keep it out of the state file?**
<details><summary>Answer</summary>No. It only hides it in CLI and plan output. The value is stored in plain text in state. To keep secrets out of state, use ephemeral values and write-only attributes where supported (lesson 09), and protect the backend.</details>

---

## 📚 Official docs

- State: https://developer.hashicorp.com/terraform/language/state
- `moved` blocks: https://developer.hashicorp.com/terraform/language/modules/develop/refactoring
- `removed` blocks: https://developer.hashicorp.com/terraform/language/block/removed
- Import blocks and config generation: https://developer.hashicorp.com/terraform/language/import
- `terraform state` commands: https://developer.hashicorp.com/terraform/cli/commands/state
- Refresh-only mode: https://developer.hashicorp.com/terraform/cli/commands/plan#planning-modes

---

**Previous:** [01 – How Terraform works internally](../01-how-terraform-works-internally/Readme.md)  |  **Next:** [03 – Remote state backends and locking](../03-remote-state-backends-and-locking/Readme.md)
