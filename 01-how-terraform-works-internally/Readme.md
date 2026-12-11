# How Terraform Works Internally  🏗️

> Terraform is a small program (the **core**) that reads your code, builds a graph, and asks separate **provider** programs to do the real work. Once you can picture that, plans stop being magic.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~60 min | **Cost:** free (local only, nothing is created in any cloud)

---

## 🧠 The big idea (real-world analogy)

Think of a **building site**.

- You (the owner) hand a **blueprint** to the **site manager**.
- The site manager does not lay a single brick. He reads the blueprint, works out the order ("walls before roof"), and phones **specialist contractors**: an electrician, a plumber, a bricklayer.
- Each contractor only knows their own trade. The manager only knows how to plan, order and talk to them.
- The manager keeps a **site diary** of what was built and where. Next morning he reads the diary, compares it to the blueprint, and decides what work is left.

| Analogy | Terraform term |
|---|---|
| Blueprint | Your `.tf` configuration |
| Site manager | **Terraform core** (the `terraform` binary) |
| Specialist contractors | **Providers** (`terraform-provider-google`, `-random`, `-local`) |
| Phone line to a contractor | **gRPC plugin protocol** |
| "Walls before roof" ordering | **Dependency graph** |
| Site diary | **State** |
| Manager checks the diary against the real site | **Refresh** |
| Written work order for tomorrow | **Plan** (and the saved plan file) |

> 💡 **Where the analogy breaks:** a human manager can improvise. Core cannot. It only knows what the provider's **schema** tells it. If a provider says "this field forces replacement", core will plan a replacement, even if you think that is silly. Core is generic. Providers hold all the cloud knowledge.

---

## 🤔 Why does this matter at scale?

You already write working configs. So why learn the insides? Because every hard problem in real teams is a symptom of how the engine works:

- "Why did Terraform want to **replace** my database when I only changed a label?" You need to know what the provider schema says about each argument.
- "Why is `plan` taking **14 minutes**?" You need to know that refresh makes one API call per resource, and that the graph walk is parallel but limited.
- "Why does it say `(known after apply)` and then my `for_each` **fails**?" You need to know the difference between plan time and apply time.
- "Why did two teammates get **different** provider versions?" You need to know what the lock file does.
- "Why is `-target` **dangerous**?" Because it makes core build a smaller graph than the real one.

Without this mental model, people memorise commands and panic when output surprises them. With it, you can predict the output before you press Enter.

---

## ⚡ In one minute

- `terraform` is **core**. It parses HCL, builds a **graph**, walks it, and keeps **state**.
- Each provider is a **separate program** (a plugin). Core starts it, talks to it over **gRPC**, and stops it.
- Plan = **refresh** (read the real world) + **diff** (config vs state) + a **proposed new state**.
- Apply = walk the graph again and call the provider's create / update / delete for each change.
- Independent things run **in parallel** (default 10 at once). Dependent things run in order.
- State exists to map "this block in code" to "this real thing" and to cache attributes.
- `.terraform/` holds downloaded plugins and modules. `.terraform.lock.hcl` pins exact provider versions and checksums. Commit the second, never the first.

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Core** | The `terraform` binary. Parses config, builds graph, manages state, runs the plan/apply engine. Knows nothing about GCP. |
| **Provider** | A separate program that knows one API (Google, AWS, random...). Core talks to it. |
| **Schema** | The provider's list of resource types and their arguments, with flags like Required, Computed, ForceNew. |
| **gRPC** | A fast way for two programs to call each other's functions. Core is the client, provider is the server. |
| **Graph** | Boxes (resources, variables, outputs...) and arrows (X needs Y). |
| **Vertex / node** | One box in the graph. |
| **Edge** | One arrow in the graph. |
| **Walk** | Visiting every node in the graph in a legal order. |
| **Refresh** | Reading the real object from the API to update what state remembers. |
| **Proposed new state** | What the object would look like if your config were applied. The provider turns it into the **planned state**. |
| **Known after apply** | A value that cannot be known until the real object exists (for example an ID). |
| **Lock file** | `.terraform.lock.hcl`. Records provider versions and checksums. |
| **Plugin cache** | A shared folder so many projects do not download the same provider again. |

---

## 🛠️ Before you start

This lesson **assumes you already know**:

- `terraform init`, `plan`, `apply`, `destroy` and what they print.
- Writing resources, variables, outputs, locals and `count`.
- That a state file exists and roughly what it is for.

You need Terraform **1.9 or newer** (this was written against the 1.15 line) and internet access for `init` to download two tiny providers.

**Cost:** zero. We only use the `random`, `local` and built-in `terraform_data` resources. Files are written under `out/` next to the config.

The code for this lesson is in this folder: `main.tf`. It makes:

- a dependency chain: `random_pet` → `local_file` (small and easy to read),
- five independent "slow jobs" that each sleep for 2 seconds (so we can watch parallelism),
- one resource that waits for all five jobs.

---

## 1. The three layers: core, providers, you

Start with the picture. Everything else hangs off it.

```
 your .tf files            terraform (core)                providers (plugins)
┌──────────────┐        ┌────────────────────┐        ┌───────────────────────┐
│ resource ... │ parse  │ 1. load config     │  gRPC  │ terraform-provider-   │
│ variable ... │ ─────► │ 2. build graph     │ ◄────► │   google  ──► GCP API │
│ module ...   │        │ 3. walk graph      │        │ terraform-provider-   │
└──────────────┘        │ 4. read/write state│        │   random  (no API)    │
                        └─────────┬──────────┘        └───────────────────────┘
                                  │
                           ┌──────▼───────┐
                           │ state backend│  (local file, GCS bucket, ...)
                           └──────────────┘
```

**Core is responsible for:**

- Reading HCL and evaluating expressions (`var.x`, `for`, functions).
- Building and walking the dependency graph.
- Reading and writing state, and locking it.
- Showing you the plan and asking for approval.

**A provider is responsible for:**

- Telling core its **schema**: which resources exist and what each argument is.
- Validating config for its own resources.
- Deciding what a change means: update in place or replace.
- Making the real API calls: create, read, update, delete.

> 🧩 Providers are **not** compiled into Terraform. That is why `init` downloads them. It is also why the `terraform` binary stays small and why one provider can be upgraded without touching core.

The only provider shipped inside core is the **built-in** `terraform.io/builtin/terraform` provider. It gives you `terraform_data` and the `terraform_remote_state` data source. You never download it.

---

## 2. How core talks to a provider (the plugin protocol)

When you run `terraform plan`, core **starts each provider as a child process**. The conversation looks like this:

1. Core runs the provider binary from `.terraform/providers/...`.
2. The provider prints a one-line **handshake** on its standard output. It says: the protocol version, the network address to connect to (a unix socket on Linux/macOS), and so on. A secret "magic cookie" environment variable stops you from running a provider binary by hand by mistake.
3. Core connects to that address and speaks **gRPC**.
4. Core calls functions (RPCs). The provider answers.
5. When the run ends, core tells the provider to stop and the process exits.

The protocol is called the **Terraform plugin protocol**. There are two versions in use today: **5** and **6**. Protocol 6 mainly adds support for newer schema features such as nested attributes. Providers built on the modern **terraform-plugin-framework** can use 6. Both work with current core, and you do not choose. Core reads which one the provider speaks.

### The RPC calls you should know by name

| RPC (function core calls) | When core calls it | What it is for |
|---|---|---|
| `GetProviderSchema` | Early, every run | "Tell me all your resources and arguments." |
| `ValidateProviderConfig` / `ValidateResourceConfig` | During validate and plan | "Is this config shape allowed?" |
| `ConfigureProvider` | Before real work | Hands the provider its credentials, project, region. |
| `ReadResource` | During refresh | "Look at the real thing, tell me its current attributes." |
| `PlanResourceChange` | During plan | "Given prior state and proposed state, what will the result be? Does it need replacement?" |
| `ApplyResourceChange` | During apply | "Do it: create, update or delete." |
| `ImportResourceState` | During import | "Here is an ID, build a state entry for it." |
| `UpgradeResourceState` | On load of old state | "Convert this old-format state to the current schema." |

A few of the names in a real trace differ slightly (the trace labels `ValidateResourceConfig` as `ValidateResourceTypeConfig`, and `ConfigureProvider` as `Configure`). The idea is the same.

> 🔍 You will see all of these yourself in step 4 of the Hands-on, by turning on `TF_LOG=TRACE`.

### Why this design is good news for you

- A provider crash does not crash the machine. Core reports "plugin did not respond".
- Anyone can write a provider in any language that speaks gRPC. In practice almost everyone uses Go.
- Provider bugs are **separate** from core bugs. "Resource X plans a replacement every time" is almost always a provider schema issue, not a Terraform core issue.

---

## 3. The dependency graph

Core turns your config into a **directed acyclic graph** (DAG). "Directed" means arrows have a direction. "Acyclic" means no loops. A loop would mean A needs B and B needs A, which can never finish. Core reports that as **Cycle:** and stops.

### Where do the arrows come from?

1. **References.** If `local_file.note` uses `random_pet.name.id` in its content, there is an arrow `local_file.note → random_pet.name`.
2. **`depends_on`.** You write the arrow by hand.
3. **Structural rules core adds itself.** For example an output depends on the things it reads. A resource depends on its provider configuration. A module's resources depend on the module's input variables.

Here is the graph for this lesson's `main.tf`. Run it yourself:

```bash
terraform graph
```

```
digraph G {
  rankdir = "RL";
  node [shape = rect, fontname = "sans-serif"];
  "local_file.note" [label="local_file.note"];
  "random_pet.name" [label="random_pet.name"];
  "terraform_data.after_jobs" [label="terraform_data.after_jobs"];
  "terraform_data.slow_job" [label="terraform_data.slow_job"];
  "local_file.note" -> "random_pet.name";
  "terraform_data.after_jobs" -> "terraform_data.slow_job";
}
```

Read `A -> B` as "A **depends on** B". Arrows point at the thing that must happen **first**. Notice `slow_job` appears once even though `count = 5`. The simple `terraform graph` shows **config-level** nodes, not instances.

### Two graphs: config graph and plan graph

`terraform graph` (default) draws a simplified view. The graph Terraform really walks is bigger. Ask for it with a type:

```bash
terraform graph -type=plan
```

`-type` accepts `plan`, `plan-refresh-only`, `plan-destroy` and `apply`. The plan graph includes extra nodes core adds: provider nodes, "close provider" nodes, root and output nodes, and so on. Nodes also expand into **instances** (`slow_job[0]`... `slow_job[4]`) once `count` and `for_each` are known.

To draw a picture (needs Graphviz installed, optional):

```bash
terraform graph -type=plan | dot -Tsvg > graph.svg
```

### Destroy reverses the arrows

On destroy, core walks the **same graph backwards**. Things that depend on others are destroyed **first**. That is why you can destroy a subnet only after the VM that uses it.

> 🧠 **Key insight:** the graph is built from **references**. If two resources do not reference each other and you add no `depends_on`, Terraform assumes they are independent and may create them in any order, at the same time. Most "race condition" bugs in Terraform are a **missing edge**.

---

## 4. The walk: how the graph becomes actions

Having a graph is not enough. Core must **walk** it.

The rule is simple:

> A node can start as soon as **all nodes it depends on are finished**.

So the walk is **concurrent**, not a straight line. Picture a waiting room where each person may enter once their parents have left.

```
random_pet.name ─► local_file.note            (a chain: runs in order)

slow_job[0] ┐
slow_job[1] │
slow_job[2] ├─► after_jobs                    (five run together, then one)
slow_job[3] │
slow_job[4] ┘
```

### The parallelism limit

Core will not start unlimited work at once. It uses a **semaphore** (a counter of free slots). The default is **10** concurrent node operations. You can change it:

```bash
terraform apply -parallelism=2
```

- Raise it if you have hundreds of independent resources and the API is fast.
- Lower it if the API rate-limits you (`429 Too Many Requests`) or the backend is fragile.
- It limits how many nodes run **at once**, not how many API calls a node makes. A single resource can still make several calls.

In our lesson, five jobs sleep 2 s each. With the default you should wait about **2 seconds** for all five. With `-parallelism=1`, about **10 seconds**. Same config, different walk.

### Different walks for different jobs

Core does not just walk "the graph" once. It uses different walks:

| Walk (as shown in debug logs) | What it does |
|---|---|
| `walkInit` | Early setup. |
| `walkValidate` | Checks config makes sense without touching the real world. |
| `walkPlan` | Refreshes and computes the diff. |
| `walkApply` | Executes the changes. |
| `walkDestroy`, `walkImport` | The same idea for destroy and import. |

You will see these exact words in the trace log in the Hands-on.

---

## 5. Plan versus apply (what each one really does)

You know both commands. Here is what happens inside.

### `terraform plan`, step by step

1. **Load**: read `.tf` files, variables, and the backend config.
2. **Load state** from the backend (and take the lock, unless `-lock=false`).
3. **Upgrade** old state to the current schema if needed (`UpgradeResourceState`).
4. **Validate**: build the validate graph and walk it.
5. **Refresh**: for each resource in state, call `ReadResource`. This updates the in-memory state with what really exists. (Skipped with `-refresh=false`.)
6. **Plan**: for each resource in config, build a **proposed new state** from config + prior state, and call `PlanResourceChange`. The provider returns the **planned state** and a list of attributes that force replacement.
7. **Compare** planned state to prior state. Differences become `+`, `~`, `-` or `-/+`.
8. **Print** the plan. Release the lock.

Important details:

- **Plan does not change real infrastructure.** It does read it (step 5) and it does take the state lock.
- Plan does **not write** the refreshed values to the state file. They live in memory and in the plan. (`apply -refresh-only` is the command that saves refreshed values.)
- Values that are not known yet appear as `(known after apply)`. Core keeps them as **unknown** values and carries them through expressions.

### `terraform apply`, step by step

1. Without a saved plan: run the whole plan above first, then ask you to type `yes`.
2. With a saved plan (`terraform apply tfplan`): skip planning. Load the plan file and apply exactly what it says.
3. Take the lock. **Check the state is still the one the plan was based on.** (The plan file records the state serial and lineage. If someone else applied in between, core refuses with "Saved plan is stale".)
4. Walk the graph with `walkApply`. For each node, call `ApplyResourceChange`.
5. **After each resource**, core writes the new state (to the backend). It does not wait for the end.
6. Release the lock.

> ⚠️ Step 5 is the reason a **half-failed apply** leaves you with a partly updated state. That is expected and correct: whatever was made is remembered. We study recovery in lesson 21.

### Unknown values and why `for_each` can fail

A value can be unknown during plan. Terraform can tolerate that in most places, but **not** in the keys of `count` and `for_each`, because core must know how many instances exist to build the graph.

```hcl
# This fails at plan time if the set depends on something not created yet:
resource "local_file" "x" {
  for_each = toset(some_resource.not_yet_created.names)   # unknown at plan
  ...
}
```

Error text: `The "for_each" set includes values derived from resource attributes that cannot be determined until apply`. The fix is to key `for_each` on values you know now (config input, a map you write), not on computed IDs.

---

## 6. Refresh and drift

**Refresh** is core calling `ReadResource` on everything in state. It answers: "does the real world still match my notes?"

When something changed outside Terraform (someone edited a firewall rule in the console), this is **drift**. During plan, Terraform shows:

```
Note: Objects have changed outside of Terraform

Terraform detected the following changes made outside of Terraform since the last "terraform apply"
```

then plans to put things back to match your config.

There are three modes you should know:

| Command | Reads real world? | Writes state? | Use it for |
|---|---|---|---|
| `terraform plan` | yes | no | Normal planning. |
| `terraform plan -refresh=false` | no | no | Fast plan when you trust state. Hides drift. |
| `terraform plan -refresh-only` | yes | no | "Show me drift only, propose nothing else." |
| `terraform apply -refresh-only` | yes | **yes** | Accept drift into state without changing the real thing. |

Cost of refresh: **one or more API calls per resource**. For 3,000 resources that is thousands of calls on every plan. This is the main reason large stacks get slow (lesson 19 covers splitting them).

---

## 7. What state is really for

Beginners say "state is Terraform's memory". Architects say what the memory is **used for**. Four jobs:

1. **Mapping.** Config says `google_storage_bucket.logs`. Real world has a bucket called `acme-logs-7f3`. State is the only place that links them. Without it, Terraform cannot tell your bucket from any other.
2. **Metadata.** Dependencies for deleted resources, provider used for each resource, the `create_before_destroy` choice and so on. When you delete a block from config, core must still know how to order the destroy.
3. **Performance.** State caches every attribute, so `plan` can often read from it instead of fetching. (With refresh on, it still verifies.)
4. **Syncing a team.** A shared state with locking means two people cannot make conflicting changes.

Each state has two numbers that matter internally:

- **`lineage`**: a random ID created when the state is first made. It identifies "this is the same history". Pushing a state with a different lineage is refused.
- **`serial`**: a counter that goes up on every write. Core refuses to overwrite a higher serial with a lower one.

Both are safety checks that stop you from accidentally pasting the wrong file over the real one. You can see them in a state file:

```json
{
  "version": 4,
  "terraform_version": "1.15.8",
  "serial": 7,
  "lineage": "3c1f...",
  "outputs": { ... },
  "resources": [ ... ]
}
```

Lesson 02 goes deep into the file and how to repair it.

---

## 8. The `.terraform` directory and the lock file

After `init`, look around:

```
.terraform/
├── providers/
│   └── registry.terraform.io/hashicorp/random/3.x.x/darwin_arm64/terraform-provider-random_v3.x.x_x5
├── modules/
│   └── modules.json          (only if you use modules: which source is where)
└── terraform.tfstate         (only if you use a backend: a cached copy of backend settings, NOT your state)
.terraform.lock.hcl
```

| Item | Commit to git? | Why |
|---|---|---|
| `.terraform/` | **No** | Big binaries, machine specific, easy to recreate with `init`. |
| `.terraform.lock.hcl` | **Yes** | Makes everyone use the same provider version. |
| `terraform.tfstate` (local) | **No** | May hold secrets. Use a remote backend. |

> 🪤 The file `.terraform/terraform.tfstate` is **not** your state. It only remembers which backend you configured. People delete it by mistake or panic when they see "tfstate" in `.terraform`. It is safe, it is just a cache. If you change backend settings, `init` will tell you to run `init -reconfigure` or `-migrate-state`.

### What the lock file records

```hcl
provider "registry.terraform.io/hashicorp/local" {
  version     = "2.9.1"
  constraints = "~> 2.5"
  hashes = [
    "h1:...",   # hash of the provider package contents
    "zh:...",   # hash of the downloaded zip, as published
  ]
}
```

- **`version`**: the exact version chosen on the first `init`. Later runs reuse it. A `~> 2.5` constraint would allow 2.10, but the lock file keeps you on 2.9.1 until you run `terraform init -upgrade`.
- **`constraints`**: a copy of your `required_providers` constraint. If you change the constraint and it no longer fits the lock, `init` tells you to use `-upgrade`.
- **`hashes`**: checksums. `h1:` hashes cover the unpacked provider for one platform; `zh:` hashes cover the release zip files as published. When core installs a provider it checks the package against these. If someone swaps a binary on the registry, the check fails.

### The multi-platform trap

If a Mac developer runs `init` and commits the lock file, it may contain hashes for only the Mac build. The Linux CI then fails with a "does not match any of the checksums" error. Fix it once for all platforms:

```bash
terraform providers lock \
  -platform=linux_amd64 \
  -platform=darwin_arm64 \
  -platform=darwin_amd64
```

Commit the result. We cover mirrors and offline installs in lesson 08.

### Plugin cache (performance)

Ten stacks, each downloading a 100 MB Google provider, wastes time and bandwidth. Set a shared cache:

```bash
export TF_PLUGIN_CACHE_DIR="$HOME/.terraform.d/plugin-cache"
mkdir -p "$TF_PLUGIN_CACHE_DIR"
```

`init` then links from the cache. The directory must exist first. Do not share one cache between parallel `init` runs without testing it in your CI.

---

## 9. Looking inside: the debugging tools

Four tools show the engine at work. Learn them now, you will use them in lesson 21.

### `TF_LOG`

Environment variable. Levels from quiet to loud: `ERROR`, `WARN`, `INFO`, `DEBUG`, `TRACE`.

```bash
TF_LOG=TRACE TF_LOG_PATH=trace.log terraform plan
```

Useful variants:

- `TF_LOG_CORE=TRACE` only core messages.
- `TF_LOG_PROVIDER=TRACE` only provider messages (the API calls, HTTP bodies).
- `TF_LOG_PATH=file` writes to a file instead of the screen.

> ⚠️ A TRACE log from a cloud provider can contain **tokens and request bodies**. Never paste it into a public ticket without reading it first.

### `terraform graph`

Shown above. Use `-type=plan` to see what will really be walked.

### `terraform console`

An interactive prompt that evaluates expressions against current state:

```bash
terraform console
> random_pet.name.id
> upper("abc")
```

### `terraform show -json` and `terraform providers`

- `terraform show -json tfplan` prints the plan as JSON, handy for policy checks (lesson 17).
- `terraform providers` prints which providers each module needs, as a tree.
- `terraform providers schema -json` prints **every resource and argument** each provider declares. This is the real source of truth for "does argument X exist, and is it Optional or Computed".

---

## 🏗️ Architect's view

### Trade-offs: where do you let the engine do the work?

| Decision | Option | Pros | Cons | Choose when |
|---|---|---|---|---|
| Plan freshness | Full refresh (default) | Detects drift, safest | Slow on big stacks, many API calls | Normal PR plans, drift jobs |
| | `-refresh=false` | Very fast | Blind to drift, can apply on stale data | Quick local iteration, huge stacks with a separate scheduled drift job |
| Apply mode | Plan then apply interactively | Humans see the plan | Plan can differ from what applies | Learning, small teams |
| | Saved plan (`plan -out` then `apply tfplan`) | Applies exactly what was reviewed, fails if state moved | Plan file holds secrets, must be stored safely | CI/CD with approval gates |
| Parallelism | Default 10 | Good for most APIs | Can hit quotas | Most stacks |
| | Lower (2 to 5) | Fewer 429 errors | Slower | Rate-limited APIs, fragile targets |
| | Higher (20 to 50) | Faster big applies | More quota errors, harder to debug | Large, fast APIs, with retries |
| Provider install | Direct from registry | Simple | Needs internet, trusts registry | Dev laptops |
| | Network mirror / filesystem mirror | Offline, controlled | You operate the mirror | Regulated or air-gapped CI |

### Failure modes and blast radius

| Failure | What actually happens | Blast radius |
|---|---|---|
| Provider process crashes mid-apply | Core reports "plugin crashed". State is saved up to the last finished resource. | One resource may be half-made and missing from state (orphan). |
| `terraform` killed (Ctrl+C twice, CI timeout) | Lock may stay held. Last write may be missing. | Possible stale lock, possible orphan. |
| Provider upgraded silently | Schema changes, plan shows surprise replacements. | Everything that provider manages. The lock file is your protection. |
| Missing graph edge | Resources created in wrong order, flaky first apply, passes on the second run. | Usually small but confusing. |
| Slow refresh | Pipeline times out, people skip plans. | Process failure, not infrastructure failure. |

### Limits you will meet

- Default parallelism **10**. Cloud API quotas (for example per-minute write quotas per project) are usually the real ceiling.
- State is **one JSON document**, read and written **whole** on every operation. A state of 50 MB makes everything slow, even a one-resource change.
- Plan time grows roughly with the number of resources in the state, because of refresh. Splitting stacks (lesson 19) is the main cure.

### Security

- A **saved plan file** contains the planned values, which can include secrets. Treat it like state: encrypted storage, short life, restricted access.
- `TF_LOG=TRACE` output can leak credentials.
- The lock file is a **supply-chain control**: it detects a changed provider binary. Do not delete it to "fix" errors.
- Providers run with **your credentials**. A malicious provider could read them. Only use providers from sources you trust, and pin versions.

### Cost

Zero cost in this lesson. In real life, the cost of this knowledge is mostly **CI minutes**: a 10-minute refresh on every PR, times 50 PRs a day. Understanding refresh and parallelism is how you cut that.

### Anti-patterns

- Deleting `.terraform.lock.hcl` when `init` complains.
- Committing `.terraform/`.
- Using `-target` as a normal workflow (it builds a partial graph, see lesson 07).
- Raising `-parallelism` to 100 to "go faster", then fighting quota errors.
- Hiding a dependency in a string (a hard-coded name) instead of a reference, so no edge is created.

### What big teams do

- Commit the lock file with hashes for **every platform** the team and CI use.
- Use a shared plugin cache or an internal provider mirror in CI.
- Run `plan -out` in the PR job and `apply` of that **same saved plan** after approval.
- Keep stacks small so refresh stays under a few minutes.
- Add `-parallelism` tuning per stack only when they have measured a quota problem.

---

## 🧪 Hands-on

All local and free. Work inside this folder.

### 1. Initialise and look inside

```bash
terraform init
ls -a
ls .terraform/providers/registry.terraform.io/hashicorp/
cat .terraform.lock.hcl
```

✅ **You should see:** a `.terraform` folder with `local` and `random` inside `providers/registry.terraform.io/hashicorp/`, and a lock file with a `provider` block for each, containing `version`, `constraints` and `hashes`. You will **not** see a `terraform_data` provider, because it is built in.

**What just happened?** Core read `required_providers`, picked the newest version matching each constraint, downloaded the plugin binaries, recorded exact versions and checksums in the lock file.

### 2. Draw the graph

```bash
terraform graph
terraform graph -type=plan | head -60
```

✅ **You should see:** a short list with arrows like `"local_file.note" -> "random_pet.name"`. The second command prints a longer graph with extra nodes (provider nodes, `[root]` nodes) and instances such as `terraform_data.slow_job[0]`.

**What just happened?** The first graph is the config-level view. The second is the graph core really walks. Find the five `slow_job` nodes: none of them has an arrow to another `slow_job`. That is why they can run together.

### 3. See plan versus saved plan

```bash
terraform plan -out=tfplan
terraform show tfplan | head -30
terraform show -json tfplan | head -c 600
```

✅ **You should see:** `Plan: 8 to add, 0 to change, 0 to destroy.` and a line `Saved the plan to: tfplan`. `pet_name` is shown as `(known after apply)`. `terraform show -json` prints JSON starting with `{"format_version":...`.

**What just happened?** Core refreshed (nothing to refresh yet), built the plan, and wrote it to a binary file that also contains the config and the prior state. Open it with `strings tfplan | head` to prove to yourself it is not secret-free: plan files are sensitive.

### 4. Watch the conversation with the provider

```bash
TF_LOG=TRACE TF_LOG_PATH=trace.log terraform plan > /dev/null
wc -l trace.log
grep -m1 "Terraform version" trace.log
grep "Starting graph walk" trace.log
grep -m3 -E "starting plugin|plugin address|using plugin" trace.log
grep -o "tf_rpc=[A-Za-z]*" trace.log | sort | uniq -c
```

✅ **You should see:**

- one line with `Terraform version: 1.xx.x`,
- graph walks such as `walkInit`, `walkValidate`, `walkPlan`,
- lines saying `starting plugin`, a `plugin address` on a unix socket, and `using plugin: version=5` (or 6),
- a count of RPC names including `GetProviderSchema`, `ValidateResourceTypeConfig`, `Configure`, `PrepareProviderConfig` and `PlanResourceChange`.

**What just happened?** You read the real protocol conversation. The numbers will not match this text exactly; the pattern will. Notice the plan **validates, then configures, then plans**. If you ran it after an apply you would also see `ReadResource` (refresh).

### 5. Parallel versus serial apply

This is the one place we **run apply**, so do it yourself in your own terminal (it only creates local files and sleeps):

```bash
time terraform apply -auto-approve
```

✅ **You should see:** `Apply complete! Resources: 8 added`. The `real` time is roughly 2 to 4 seconds, because five 2-second jobs ran together.

Now destroy and redo it with one slot:

```bash
terraform destroy -auto-approve
time terraform apply -auto-approve -parallelism=1
```

✅ **You should see:** `real` time of roughly 10 to 12 seconds.

**What just happened?** Same graph, same resources. Only the semaphore size changed. The five jobs had no edges between them, so with 10 slots they overlapped, with 1 slot they queued.

### 6. See the lock held during an apply

Run a slower apply in terminal one:

```bash
terraform destroy -auto-approve
terraform apply -auto-approve -var job_seconds=8
```

While it runs, in a **second terminal** in the same folder:

```bash
terraform plan
```

✅ **You should see:** in the second terminal, `Error: Error acquiring the state lock`, with a lock ID, the operation (`OperationTypeApply`), who holds it and when it started.

**What just happened?** Even the local backend locks state while an apply runs. A plan wants the lock too (to read a consistent state), so it was refused. Lesson 03 covers locking on shared backends. When the apply finishes, the same `plan` works.

### 7. Peek at the lock file rules

```bash
terraform init -upgrade
cat .terraform.lock.hcl
terraform providers lock -platform=linux_amd64 -platform=darwin_arm64
cat .terraform.lock.hcl
```

✅ **You should see:** after `providers lock`, each provider has more `h1:` entries, one per platform.

**What just happened?** You pre-computed hashes for platforms you are not on. That is exactly what you do before committing a lock file used by Linux CI.

---

## 🧹 Clean up

```bash
terraform destroy -auto-approve
rm -rf out trace.log tfplan .terraform .terraform.lock.hcl
```

Nothing outside this folder was touched.

---

## ⚠️ Common mistakes

| Mistake | Why it hurts | Fix |
|---|---|---|
| Deleting the lock file to "fix" a checksum error | Removes the supply-chain check | Run `terraform providers lock` for all platforms |
| Reading `.terraform/terraform.tfstate` as your state | It is only a backend cache | Use `terraform state pull` |
| Hard-coding a name that another resource creates | No graph edge, so wrong order | Reference the attribute |
| Using `depends_on` everywhere "to be safe" | Hides real data flow, forces extra replacements | Only when no reference exists (lesson 07) |
| Expecting `plan` to write refreshed values into state | It does not; only `apply` or `apply -refresh-only` does | Use `apply -refresh-only` to accept drift |
| `for_each` keyed on a computed value | Unknown at plan time, error | Key on config inputs you control |
| Pasting a TRACE log in a public issue | Can contain tokens | Read and redact first |
| Assuming `-parallelism` makes one resource faster | It only affects how many nodes run together | Reduce resources per stack instead |

---

## ✅ Check yourself

**1. Which program makes the actual call to the Google API: Terraform core or the provider?**
<details><summary>Answer</summary>The provider. Core only plans and orders. It sends gRPC requests such as <code>PlanResourceChange</code> and <code>ApplyResourceChange</code> to the provider, and the provider calls the cloud API.</details>

**2. You run `terraform plan` and it shows `(known after apply)` for an attribute. Does that mean something is wrong?**
<details><summary>Answer</summary>No. It means the value is computed by the provider only when the object is created or updated (for example an ID). Core carries it as an unknown value. It only becomes a problem if you use it where the value must be known at plan time, such as the keys of <code>for_each</code>.</details>

**3. What is the difference between `plan -refresh-only` and `apply -refresh-only`?**
<details><summary>Answer</summary>Both read the real world. The plan form only shows the drift and writes nothing. The apply form (after you approve) writes the refreshed values into state, accepting the drift without changing real infrastructure.</details>

**4. A teammate's CI fails with a provider checksum mismatch, but it works on their Mac. What happened and how do you fix it?**
<details><summary>Answer</summary>The committed lock file only has hashes for the Mac platform. Run <code>terraform providers lock</code> with <code>-platform</code> flags for every platform you use (for example linux_amd64) and commit the updated lock file.</details>

**5. (Architect) Plans take 12 minutes on a stack of 2,500 resources. Give three different ways to reduce this and the risk of each.**
<details><summary>Answer</summary>(a) Split the stack by lifecycle and blast radius so each plan refreshes fewer resources. Risk: you now manage cross-stack dependencies. (b) Use <code>-refresh=false</code> on PR plans and run a scheduled full refresh for drift. Risk: PR plans can hide drift. (c) Raise <code>-parallelism</code> if the API quota allows. Risk: 429 errors and harder debugging. Also consider provider-level caching and fewer data sources.</details>

**6. (Architect) Why is applying a saved plan better than running `apply` after approval in CI?**
<details><summary>Answer</summary>A fresh <code>apply</code> re-plans, so what runs may differ from what the reviewer approved (someone merged another change, or the real world drifted). A saved plan applies exactly the reviewed actions, and Terraform refuses it if the state has changed since. The cost is that the plan file may contain secrets, so it must be stored in protected, short-lived storage.</details>

---

## 🎤 Interview questions

**Q1. Explain how Terraform core and providers communicate.**
<details><summary>Answer</summary>Core launches each provider as a child process. They perform a handshake on stdout, then core connects over gRPC (plugin protocol 5 or 6) on a local socket. Core calls RPCs like GetProviderSchema, ValidateResourceConfig, ConfigureProvider, ReadResource, PlanResourceChange and ApplyResourceChange. The provider returns results. The process is stopped at the end of the run.</details>

**Q2. How does Terraform decide the order of operations?**
<details><summary>Answer</summary>It builds a directed acyclic graph from references between blocks, plus explicit <code>depends_on</code>, plus structural edges it adds itself. It walks the graph concurrently: a node starts when everything it depends on has finished, limited by a parallelism semaphore (default 10). Destroy walks the reverse order.</details>

**Q3. What is the purpose of the dependency lock file and what goes wrong without it?**
<details><summary>Answer</summary>It pins the exact provider version and records checksums. Without it, <code>init</code> picks the newest version allowed by constraints, so two people (or CI and a laptop) can run different versions and get different plans. It also guards against a tampered provider package.</details>

**Q4. What happens inside a plan, and does plan change infrastructure?**
<details><summary>Answer</summary>It loads state, refreshes with ReadResource, builds a proposed state from config and calls PlanResourceChange for each resource, then diffs planned against prior state. It does not change real infrastructure and does not save refreshed values to state, but it does call read APIs and takes the state lock.</details>

**Q5. Why can't `for_each` use a value that is only known after apply?**
<details><summary>Answer</summary>Core must know how many instances exist to expand the graph at plan time. Unknown keys make the instance set unknowable, so Terraform errors. Key <code>for_each</code> on values from config or from data that is known at plan time.</details>

**Q6. What are state `lineage` and `serial`?**
<details><summary>Answer</summary>Lineage is a random ID given when a state is created, identifying one history. Serial increments with each write. Terraform refuses to overwrite a state with a different lineage or a lower serial unless forced, which prevents pasting the wrong file over the real state.</details>

---

## 📚 Official docs

- Terraform internals overview: https://developer.hashicorp.com/terraform/internals
- Resource graph: https://developer.hashicorp.com/terraform/internals/graph
- Plugin protocol: https://developer.hashicorp.com/terraform/plugin/terraform-plugin-protocol
- Debugging Terraform (`TF_LOG`): https://developer.hashicorp.com/terraform/internals/debugging
- Dependency lock file: https://developer.hashicorp.com/terraform/language/files/dependency-lock
- `terraform graph`: https://developer.hashicorp.com/terraform/cli/commands/graph

---

**Previous:** (start of the track)  |  **Next:** [02 – Advanced state management](../02-advanced-state-management/Readme.md)
