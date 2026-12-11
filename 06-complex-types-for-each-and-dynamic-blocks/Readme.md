# Complex Types, for_each and Dynamic Blocks  🏗️

> Real configs are tables of data. This lesson shows how to model them as maps of objects, reshape them with `for`, and use `for_each` and `dynamic` without creating replacement traps.

**Level:** 🔴 Intermediate → Advanced → Architect | **Time:** ~75 min | **Cost:** free (local only)

---

## 🧠 The big idea (real-world analogy)

Think of a **school with a class register**.

- Each student has a **student number** that never changes, even if their name or class does. That number is their **key**.
- The register is a table: one row per student, with columns (class, house, allergies). That is a **map of objects**.
- When you need a list of "every student in every club", you cross the student list with the club list and write one row per pair. That is `setproduct` and `flatten`.
- If you give out student numbers by **position in the line** ("you are number 3 today"), then when a student leaves, everyone behind gets a new number and the school thinks they are all different people. That is `count` with a list.

| Analogy | Terraform term |
|---|---|
| Student number | The `for_each` **key** |
| Register row | An object (`{ team = "x", ports = [...] }`) |
| The whole register | `map(object({...}))` |
| Numbering by line position | `count.index` |
| Crossing students with clubs | `setproduct`, nested `for`, `flatten` |
| A form with repeatable sections | `dynamic` block |

> 💡 **Where the analogy breaks:** a school can quietly renumber a register. In Terraform a changed key means "different object", so the old one is **destroyed** and a new one is **created**, with real consequences for databases and disks.

---

## 🤔 Why does this matter at scale?

What goes wrong in real teams:

- A list of 30 subnets is used with `count`. Someone deletes the **first** entry. Terraform plans to **destroy and recreate 29 subnets**, because every index moved down by one.
- A `for_each` key is built from a resource ID that is not known until apply. Plan fails with "cannot be determined until apply", at 5 p.m. on a Friday.
- A `dynamic` block is used for everything. The module reads like a puzzle and nobody dares to edit it.
- A key is built as `"${name}-${random_id.x.hex}"`. A harmless change re-rolls the random value and every instance is replaced.
- A giant `locals` block of nested `for` expressions is the only source of truth. It works, but no one can explain what it does.
- A change to a key naming scheme ("we will add the region to the key") is rolled out without `moved` blocks and quietly recreates a production fleet.

The skill here is not clever expressions. It is **choosing stable identities and keeping data shapes simple.**

---

## ⚡ In one minute

- Model repeated things as `map(object({...}))`. The **map key is the identity**.
- **`for_each` over a map** (or a set of strings) keeps identities stable. **`count` over a list** ties identity to position. Prefer `for_each`.
- A `for_each` key must be **known at plan time**, must be a **string**, and must not be **sensitive**.
- Reshape data with **`for` expressions**, **`flatten`**, **`setproduct`**, **`merge`**, **`zipmap`**. Always end up with a **map with a deliberate key**.
- Use `try()` and `can()` for messy input, but do not use them to hide bugs.
- Use **`templatefile`** for text files. For JSON and YAML prefer `jsonencode` and `yamlencode`.
- Use **`dynamic`** only to repeat a nested block whose count comes from data. Not for everything.
- `for_each` on a **module** call is the way to create many copies of a component.
- If a key changes, add a **`moved`** block (lesson 02).

---

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **Collection types** | `list`, `set`, `map`. Many values of **one** type. |
| **Structural types** | `object`, `tuple`. A fixed shape with **different** types per field. |
| **Key** | The name of an entry in a map or `for_each`. Becomes part of the address. |
| **Instance address** | Full name of one copy, e.g. `local_file.port_note["web-80"]`. |
| **`for` expression** | Builds a list or map by looping: `[for x in xs : f(x)]`. |
| **Splat** | Short form for "this attribute of every item": `xs[*].name`. |
| **`flatten`** | Turns a list of lists into one list. |
| **`setproduct`** | All combinations (cross product) of several sets or lists. |
| **Grouping mode (`...`)** | After a `=>` in a map `for`, collects several values under one key. |
| **Known at plan time** | A value Terraform can work out before applying. |
| **`dynamic` block** | Generates repeated nested blocks from a collection. |
| **Heredoc / template directive** | `%{ if ... }` and `%{ for ... }` inside text templates. |

---

## 🛠️ Before you start

This lesson **assumes you already know**:

- The basic types (`string`, `number`, `bool`, `list`, `map`, `object`).
- Basic `count` and `for_each`, `for` expressions, `locals`.
- Common functions (`merge`, `lookup`, `join`, `keys`, `values`).
- That `terraform console` exists.

**Cost:** free. Local files and a zip, using the `local` and `archive` providers.

Files in this folder:

| File | Purpose |
|---|---|
| `variables.tf` | `services` as a `map(object)` with `optional()`, plus environments and a JSON string |
| `main.tf` | the reshaping in `locals`, `for_each` resources, a module with `for_each`, one `dynamic` block |
| `templates/service.tftpl` | a text template with `%{ if }` and `%{ for }` |
| `modules/service_note/` | a tiny module called with `for_each` |
| `outputs.tf` | shows the reshaped data |

---

## 1. Types: object versus map, list versus set

You know the names. The part that matters at an advanced level is **what each is good for**.

| Type | Order matters? | Duplicates? | Fixed fields? | Use for |
|---|---|---|---|---|
| `list(T)` | yes | allowed | no | ordered things (a path, DNS servers) |
| `set(T)` | no | no | no | unique things (names to loop over) |
| `map(T)` | no | keys unique | no | lookup tables where all values have the **same** type |
| `object({...})` | no | n/a | **yes** | one record with different field types |
| `tuple([...])` | yes | allowed | yes | rarely written by hand |

**`map(object({...}))`** is the workhorse: a table where every row has the same columns.

```hcl
variable "services" {
  type = map(object({
    team     = string
    ports    = list(number)
    env_vars = optional(map(string), {})
  }))
}
```

Reading it:

- Outer `map(...)`: keys are service names.
- Inner `object({...})`: each row has `team` (required), `ports` (required list) and `env_vars` (optional, defaults to an empty map).

> The variable's **default** in this lesson has three services: `web`, `api`, `worker`. The key (`web`) is the identity.

### Conversions you should expect

- A `list` can be turned into a `set` with `toset()`. Order is lost and duplicates collapse.
- An `object` can be passed where a `map` is expected **if all values share a type**. Terraform converts silently in many places.
- A `set(string)` is allowed in `for_each`. A `list(string)` is **not** directly. Use `toset(list)`.

---

## 2. `count` versus `for_each`: the identity problem

This is the most important section of the lesson.

### `count` ties identity to position

```hcl
variable "names" {
  default = ["a", "b", "c"]
}

resource "local_file" "x" {
  count    = length(var.names)
  filename = "out/${var.names[count.index]}.txt"
  content  = var.names[count.index]
}
```

State has:

```
local_file.x[0]  -> "a"
local_file.x[1]  -> "b"
local_file.x[2]  -> "c"
```

Now delete `"a"` from the list. The list becomes `["b", "c"]`. Terraform compares by **index**:

| Address | Was | Now | Terraform's view |
|---|---|---|---|
| `x[0]` | a | b | **change** (a file named a.txt becomes b.txt: replace) |
| `x[1]` | b | c | **change** (replace) |
| `x[2]` | c | (gone) | **destroy** |

You removed **one** item. Terraform replaces **two** and destroys one. With servers or disks, that is an outage.

### `for_each` ties identity to a key

```hcl
resource "local_file" "x" {
  for_each = toset(var.names)
  filename = "out/${each.key}.txt"
  content  = each.key
}
```

State has `x["a"]`, `x["b"]`, `x["c"]`. Delete `"a"`: only `x["a"]` is destroyed. `b` and `c` do not move.

### The rule

> Use `count` only for **identical, interchangeable** copies (three equal workers) or an **on/off switch** (`count = var.enabled ? 1 : 0`). Use `for_each` for everything that has a **name**.

### What a good key looks like

| Good key | Why |
|---|---|
| A name you choose: `"web"`, `"api"` | Human, stable, meaningful |
| A composite of names: `"web-prod"`, `"api-8080"` | Unique, built from inputs you control |
| A value from config you will not change | Stable |

| Bad key | Why |
|---|---|
| `count.index` or list position | Moves when items are inserted or removed |
| A random value or timestamp | Changes every run or at random |
| A resource ID or any computed attribute | Unknown at plan time, so `for_each` fails |
| A value you may need to rename later | Renaming = destroy and create |

---

## 3. `for_each` rules and traps

### The three hard rules

1. **The set of keys must be known at plan time.** Not the values, the **keys**. Values may be "known after apply". Keys may not.
2. **Keys must be strings** (or numbers converted to strings). They must be **unique**.
3. **Keys cannot be sensitive.** A `for_each` key shows up in resource addresses, which are printed everywhere. If you must, use `nonsensitive()`, but only if you truly know the value is not secret.

### The classic failure

```hcl
# network.tf
resource "google_compute_subnetwork" "s" {
  for_each = var.subnets          # fine: known from config
  ...
}

# app.tf
resource "google_compute_instance" "vm" {
  for_each = toset([for s in google_compute_subnetwork.s : s.id])   # ❌ IDs are unknown until apply
  ...
}
```

Error: `The "for_each" set includes values derived from resource attributes that cannot be determined until apply`.

Fix: loop over the **same input** you used to create the subnets:

```hcl
resource "google_compute_instance" "vm" {
  for_each = var.subnets                      # keys are known now
  subnetwork = google_compute_subnetwork.s[each.key].id   # the value can be unknown, that is fine
}
```

Pattern: **key from input, value from resource**.

### Changing a key

A key change is a **new identity**. Fix state with a `moved` block (lesson 02):

```hcl
moved {
  from = local_file.deployment["api-prod"]
  to   = local_file.deployment["backend-api-prod"]
}
```

For many keys, you can generate `moved` blocks, but keep the effort in mind. **Pick key schemes carefully the first time.**

### Duplicate keys

A `for` that builds a map errors if two items produce the same key:

```
Error: Duplicate object key
```

That is usually a good thing: it catches a design problem. Use the grouping operator `...` if you really want many values per key (section 5).

---

## 4. `for` expressions: reshaping data

### The two shapes

```hcl
# list result: square brackets
[for name, svc in var.services : upper(name)]

# map result: curly braces and =>
{for name, svc in var.services : name => svc.team}
```

### Filter with `if`

```hcl
{for name, svc in var.services : name => svc if length(svc.ports) > 0}
```

Only services that expose ports are kept. The key stays the **same stable name**, which is what you want.

### From a list to a map (give it a stable key)

```hcl
{for s in var.server_list : s.name => s}
```

The names must be unique, or you get "Duplicate object key". This is the standard way to turn a list that someone gave you into something safe for `for_each`.

### Why this is so central

A `for_each` needs a **map or set**. A lot of real input comes as a **list of objects**. The skill is converting it, with a key you control.

---

## 5. Nested data: `flatten`, `setproduct`, grouping

### Pattern A: one row per (service, port) with `flatten`

Input:

```
web    -> ports [80, 443]
api    -> ports [8080]
worker -> ports []
```

Goal: a map with one entry per port, keyed like `web-80`.

```hcl
service_ports = {
  for row in flatten([
    for name, svc in var.services : [
      for port in svc.ports : {
        key     = "${name}-${port}"
        service = name
        port    = port
      }
    ]
  ]) : row.key => row
}
```

Build it **inside out**:

1. The **inner** `for port in svc.ports` makes a list of small objects for one service. For `worker` it makes an empty list.
2. The **middle** `for name, svc in var.services` makes a **list of lists**: `[[web80, web443], [api8080], []]`.
3. `flatten(...)` removes one level: `[web80, web443, api8080]`.
4. The **outer** `for row in ... : row.key => row` turns the flat list into a map with the key we built.

Real output (from `terraform console`, `local.service_ports`):

```
{
  "api-8080" = { "key" = "api-8080", "port" = 8080, "service" = "api" }
  "web-443"  = { "key" = "web-443",  "port" = 443,  "service" = "web" }
  "web-80"   = { "key" = "web-80",   "port" = 80,   "service" = "web" }
}
```

> 🧠 `worker` has no ports and just disappears. That is correct, but be sure that is what you want.

### Pattern B: every service in every environment with `setproduct`

```hcl
deployments = {
  for pair in setproduct(keys(var.services), var.environments) :
  "${pair[0]}-${pair[1]}" => {
    service = pair[0]
    env     = pair[1]
  }
}
```

- `keys(var.services)` is `["api", "web", "worker"]`.
- `var.environments` is `{"dev","prod"}`.
- `setproduct(a, b)` gives all pairs: `[["api","dev"], ["api","prod"], ...]`. That is 3 times 2 = 6 pairs.
- The `for` makes a map keyed `"api-dev"`, `"api-prod"`, and so on.

Adding a new environment adds `n` new keys and touches none of the old ones. **Adding a service adds a row per environment.** That is exactly the stable behaviour we want.

### Pattern C: grouping with `...`

```hcl
services_by_team = {
  for name, svc in var.services : svc.team => name...
}
```

The `...` after the value says "if the same key appears again, add to a list instead of failing". Result:

```
{
  backend  = ["api", "worker"]
  frontend = ["web"]
}
```

### Other tools in the box

| Function | Does | Typical use |
|---|---|---|
| `merge(a, b, ...)` | Combines maps, **later wins** | Defaults plus overrides; labels |
| `merge(list_of_maps...)` | The `...` spreads a list into arguments | Combine many maps made by a `for` |
| `zipmap(keys, values)` | Two lists to one map | Names to IDs |
| `lookup(map, key, default)` | Safe lookup | Optional settings (not for environment names, lesson 04) |
| `try(expr, fallback)` | First expression that does not error | Optional nested values, bad JSON |
| `can(expr)` | `true` if the expression works | Validation conditions |
| `one(list)` | The single element or `null` | Turning an optional `count`/`for_each` result into a value |
| `coalesce(a, b, ...)` | First non-null, non-empty | Fallback values |
| `compact`, `distinct`, `sort`, `toset` | Clean-up | Lists of names |
| `cidrsubnet` | Carve a network | Networking (lesson 12) |

### `try` and `can` without hiding bugs

```hcl
extra   = try(jsondecode(var.extra_json), {})
retries = try(local.extra.retries, 1)
```

- If the JSON is bad, `jsondecode` errors, `try` returns `{}`.
- If `retries` is missing, `try` returns `1`.

Used here, it is **intentional tolerance for optional input**. The danger: `try` also hides **typos and real bugs**, so `try(local.extra.retrys, 1)` silently returns `1` forever. Rules:

- Use it on **input you do not control** (JSON, optional fields).
- Do not wrap whole blocks of logic in `try`.
- For input shape, prefer typed `optional()` attributes. They need no `try`.

---

## 6. Templates

`templatefile(path, vars)` reads a text file and fills it in.

`templates/service.tftpl`:

```
service: ${service}
environment: ${env}
%{ if length(ports) == 0 ~}
ports: none
%{ else ~}
ports:
%{ for p in ports ~}
  - ${p}
%{ endfor ~}
%{ endif ~}
```

Syntax:

- `${ ... }` inserts a value.
- `%{ if cond }` / `%{ else }` / `%{ endif }` and `%{ for x in xs }` / `%{ endfor }` are **directives**.
- A `~` at the edge of a directive (`%{ if ... ~}`) **strips whitespace** next to it, so you do not get blank lines.
- To write a literal `${`, write `$${`.

Rendered for `api` in `dev`:

```
# Generated. Do not edit.
service: api
environment: dev
team: backend
retries: 3
ports:
  - 8080
env_vars:
  LOG_LEVEL: info
```

Guidance:

- Templates are good for **free-form text**: shell scripts, config files, startup scripts.
- For **JSON and YAML**, build a Terraform object and use `jsonencode()` or `yamlencode()`. They quote and escape correctly. Hand-written templates for JSON break on a stray quote.
- Keep logic in templates **small**. If a template has three nested loops, compute the data in `locals` first.
- Template variables are passed explicitly. A template cannot see your `locals` or resources unless you pass them.

---

## 7. Dynamic blocks (without abuse)

Some resources have **nested blocks** that can repeat, for example `ingress` rules in a security group, or `source` in `archive_file`. A `dynamic` block generates one nested block per item.

```hcl
data "archive_file" "bundle" {
  type        = "zip"
  output_path = "${path.module}/out/bundle.zip"

  dynamic "source" {
    for_each = local.service_ports

    content {
      filename = "${source.key}.txt"
      content  = "${source.value.service}:${source.value.port}"
    }
  }
}
```

Line by line:

- `dynamic "source"` says: generate nested blocks named `source`.
- `for_each` is the collection to loop over (a map here).
- Inside `content { ... }`, a temporary variable named after the block (`source`) has `.key` and `.value`.
- `content` holds what goes **inside** each generated block.

You can rename the temporary variable with `iterator = rule`, useful when nesting.

### The optional single block pattern

```hcl
dynamic "encryption" {
  for_each = var.kms_key == null ? [] : [var.kms_key]
  content {
    default_kms_key_name = encryption.value
  }
}
```

Zero items = no block, one item = one block. This is the cleanest use of `dynamic`.

### When **not** to use it

| Abuse | Why it hurts | Better |
|---|---|---|
| Making **every** nested block dynamic "just in case" | Unreadable, hard to review | Write plain blocks until you need to repeat |
| A module where each resource has `dynamic` blocks driven by free-form `any` maps | You rebuilt the provider's schema badly | Typed variables for the settings people really change |
| `dynamic` inside `dynamic` inside `dynamic` | Impossible to debug | Flatten data in `locals` first |
| Using `dynamic` to generate **resources** | It only generates nested blocks | Use `for_each` on the resource |

Rule: **if you can write the three blocks by hand and they will rarely change, do that.** Use `dynamic` when the number of blocks really comes from input data.

---

## 8. `for_each` on module calls

```hcl
module "note" {
  source   = "./modules/service_note"
  for_each = var.services

  name    = each.key
  team    = each.value.team
  out_dir = "${path.module}/out"
}
```

- One module instance per service. Addresses look like `module.note["web"].local_file.note`.
- Outputs are read by key: `module.note["web"].path`, or as a whole `module.note`, a map from key to module outputs.
- Great for "create the same component for each tenant, region or team".

Cautions:

- The module must **not contain its own `provider` block** (lesson 05).
- Removing a key **destroys the entire module instance**. That is a big blast radius. Keep an eye on what is inside.
- Keys must be known at plan time, like resources.
- Changing a key needs a `moved` block on the **module** address: `moved { from = module.note["api"], to = module.note["backend-api"] }`.
- Avoid `depends_on` on the module call (lesson 05).
- Different regions need **different provider configurations**, and a module with `for_each` cannot choose one per instance. Use separate module calls or separate stacks (lesson 08).

---

## 9. Keeping complex expressions maintainable

- **Name every step** in `locals`. `service_ports` is better than one 12-line inline expression.
- **Comment the shape** of the intermediate data (`# list of lists -> flat list -> map`).
- Check each step with `terraform console` (shown in the hands-on).
- **Outputs are a debugging tool**: output an intermediate local while you develop.
- If a transformation needs more than ~15 lines, ask whether the **input shape** is wrong. Change the variable type to what the code needs.
- Think about reviewers: a plan that says `Plan: 12 to add` for a change that should add one is a smell. Look for index or key problems.

---

## 🏗️ Architect's view

### Trade-offs

| Decision | Option | Pros | Cons | Choose when |
|---|---|---|---|---|
| Repetition | `count` | Simple, good on/off switch | Position identity | Identical copies, toggles |
| | `for_each` on a map | Stable identity | Keys must be known and meaningful | Anything with a name |
| Input shape | `list(object)` | Natural for humans to write | Needs conversion to a keyed map | Short lists, data from tools |
| | `map(object)` | Key is identity, easy lookups | Callers must invent keys | Config you control |
| Reshaping | One big `locals` expression | Compact | Opaque | Never for complex cases |
| | Small named steps | Readable, debuggable | More lines | Default |
| Nested blocks | Plain blocks | Clear | Repetitive | Few, fixed blocks |
| | `dynamic` | Data-driven | Harder to read | Count really varies |
| Text output | `templatefile` | Good for free text | Quoting bugs for JSON/YAML | Scripts, configs |
| | `jsonencode` / `yamlencode` | Always valid | Less control of layout | Structured data |
| Many copies of a component | `for_each` on module | One definition | Large blast radius per key | Tenants, regions with the same provider |
| | Separate calls/stacks | Explicit | Repetition | Different providers or lifecycles |

### Failure modes and blast radius

| Failure | Blast radius | Prevention |
|---|---|---|
| `count` index shift | Many resources replaced | `for_each` with stable keys |
| Key renamed | That resource replaced (or a whole module instance) | `moved` blocks, careful key design, plan review |
| Key built from a random or timestamp | Replacement on every apply | Keys only from config |
| `for_each` keys unknown at plan | Plan fails (safe failure) | Key from input, value from resource |
| Duplicate keys after a data change | Plan error | Include enough parts in the key |
| Silent `try` hides a typo | Wrong value forever | Limit `try` to untrusted input, add tests |
| Mass module `for_each` key removal | All resources in that instance destroyed | `prevent_destroy` on critical resources, review `-` lines |

### Limits

- Each `for_each` instance is a separate graph node. **Thousands** of instances make plans slow (lesson 19).
- Keys appear in addresses, logs and state. Do not put secrets in keys.
- A `for` expression cannot create resources. It only produces values.
- Type constraints help Terraform convert, but deeply nested `any` types become hard to reason about.
- Template files cannot call other templates recursively.

### Security

- Never use sensitive values as keys.
- Keys and instance addresses are visible in plans and CI logs.
- Rendered templates may contain secrets: treat the **result** (for example a startup script) as sensitive, and remember it is stored in state.
- Avoid putting credentials in a template that ends up as instance metadata (readable from the VM).

### Cost

A bad key change can replace expensive resources (databases, big disks, GKE node pools). The cost shows up as downtime and data restore time, not as a cloud bill line. Reading the plan for unexpected `-/+` is the cheapest insurance you have.

### Anti-patterns

- `count = length(var.list)` for named things.
- `for_each = toset(some_resource.list[*].id)`.
- `try()` wrapped around everything to "make errors go away".
- A single variable `type = any` with a comment "see docs".
- `dynamic` blocks generated from `map(any)`.
- Using list position in a map key (`"${name}-${index}"`).

### What big teams do

- Define inputs as **maps of typed objects** with keys the humans choose.
- Write a short **"key design" note** per resource family: what the key is made of and why it will not change.
- Add **plan-mode tests** that assert the **set of keys** produced from sample input (lesson 16).
- Add a CI check that flags plans with unexpected `-/+` counts.
- Keep reshaping in **small, named `locals`** with one comment on the shape of each step.

---

## 🧪 Hands-on

Free and local. Work inside this folder (`06-complex-types-for-each-and-dynamic-blocks`).

### 1. Plan and apply

```bash
terraform init
terraform plan
```

✅ **You should see:** `Plan: 12 to add, 0 to change, 0 to destroy.` That is 6 `deployment` files (3 services times 2 environments), 3 `port_note` files (web has two ports, api one, worker none), and 3 module instances. You may also see `out/bundle.zip` appear on disk during plan, because a data source runs at plan time.

```bash
terraform apply -auto-approve
ls out
cat out/api-dev.yaml
```

✅ **You should see:** files like `api-dev.yaml`, `web-prod.yaml`, `port-web-80.txt`, `note-api.txt`, and `bundle.zip`. The YAML has `LOG_LEVEL: info` for `api` and `TZ` and `LOG_LEVEL` defaults merged for others.

**What just happened?** One input map produced twelve objects, each with a stable address such as `local_file.deployment["api-dev"]` and `module.note["web"].local_file.note`.

### 2. Look at each reshaping step in `terraform console`

```bash
terraform console
```

Type these one at a time:

```
keys(var.services)
local.deployments
local.service_ports
local.services_by_team
local.retries
```

✅ **You should see:** the keys `["api", "web", "worker"]`, six deployments, three port rows, the team grouping `{backend = ["api","worker"], frontend = ["web"]}`, and `3`.

Try building your own:

```
[for s in var.services : length(s.ports)]
flatten([for n, s in var.services : s.ports])
setproduct(["a","b"], ["x","y","z"])
```

Press `Ctrl+D` to leave.

**What just happened?** `console` evaluates any expression against your real variables. It is the fastest way to build a complex `for` step by step.

### 3. Add a service: only additions

Add to the `services` default in `variables.tf`:

```hcl
    db = {
      team  = "data"
      ports = [5432]
    }
```

```bash
terraform plan
```

✅ **You should see:** `Plan: 4 to add, 0 to change, 0 to destroy.` (two deployments, one port note and one module instance). **No existing resource changes.**

Apply it.

**What just happened?** Stable keys mean a new row creates new instances and nothing else.

### 4. Remove the *first* item and see that nothing else moves

Delete the whole `web` service from the default map, then:

```bash
terraform plan
```

✅ **You should see:** only `web` things being destroyed: `deployment["web-dev"]`, `deployment["web-prod"]`, `port_note["web-80"]`, `port_note["web-443"]`, `module.note["web"]...`. Nothing for `api`, `worker` or `db` changes, **even though `web` was first.** (The zip may update because its contents changed.)

Put `web` back (do not apply the removal).

**What just happened?** With `count` on a list, removing the first item would have shifted everything. Keys prevent that.

### 5. Feel the key-change trap

Rename the service key `api` to `backend-api` in the default map and run:

```bash
terraform plan
```

✅ **You should see:** `deployment["api-dev"]` and `["api-prod"]` destroyed, `["backend-api-dev"]` and `["backend-api-prod"]` created, the `port_note["api-8080"]` replaced, and the module instance replaced. Roughly **eight** create or destroy actions for what looks like one rename.

Now add moved blocks for the module only, in a new file `moved.tf`:

```hcl
moved {
  from = module.note["api"]
  to   = module.note["backend-api"]
}
```

```bash
terraform plan
```

✅ **You should see:** `module.note["api"]... has moved to module.note["backend-api"]`. The module's note file still changes, because its content text includes the name. The other resources still need their own `moved` blocks.

**What just happened?** A renamed key is a new identity everywhere it appears. That is why keys must be chosen once, carefully. Revert the rename and delete `moved.tf`.

### 6. Feel `try`

```bash
terraform plan -var 'extra_json=not valid json'
```

✅ **You should see:** a plan that wants to change the deployment files: `retries: 3` becomes `retries: 1`. No error about bad JSON, because `try` fell back to `{}` and then to `1`.

Ask yourself: is that what you would want in production? (Often a **validation** on `extra_json` that fails loudly is better for untrusted input you must not ignore.)

### 7. Validation protects the key

Rename `worker` to `Worker_1` in the default map and run `terraform plan`.

✅ **You should see:** `Service keys must be lower case letters, digits and dashes, starting with a letter.` Revert.

### 8. Watch the dynamic block

```bash
terraform output bundle_size_bytes
```

Add a port `9999` to `api` (`ports = [8080, 9999]`), plan and apply, and run the output again.

✅ **You should see:** the zip gets bigger. One more `source` block was generated, with no change to the block definition.

---

## 🧹 Clean up

```bash
terraform destroy -auto-approve
rm -rf out .terraform .terraform.lock.hcl terraform.tfstate*
rm -f moved.tf
```

Revert any edits you made to `variables.tf` defaults.

---

## ⚠️ Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `count` over a list of named things | Index shift, mass replacement | `for_each` over a keyed map |
| `for_each` over a list | Error: must be a map or set | `toset()` or a keyed `for` |
| Key from a computed attribute | `cannot be determined until apply` | Key from input, value from resource |
| Key containing a random or timestamp | Replaced each run | Keys from stable config |
| Sensitive value in a key | Error or leak in addresses | Do not; or `nonsensitive()` if truly safe |
| Forgetting `moved` after a key rename | Destroy and create | Add `moved` blocks |
| Hand-written JSON in a template | Broken quotes | `jsonencode()` |
| `try()` around big blocks | Hides real bugs | Use it only on untrusted or optional input |
| Using `lookup(map, env, default)` for environment names | A typo gets a default | Index directly (lesson 04) |
| Nested `dynamic` three deep | Unreadable | Flatten data in `locals` first |

---

## ✅ Check yourself

**1. Why does deleting the first item of a `count` list cause mass replacement while `for_each` does not?**
<details><summary>Answer</summary>With <code>count</code> the identity is the index, so every later item shifts down and each address now refers to different data. With <code>for_each</code> the identity is the key, so removing one key only removes that instance.</details>

**2. What must be true about `for_each` keys at plan time?**
<details><summary>Answer</summary>They must be known (derivable from config and known values), unique, strings, and not sensitive. Values may be unknown until apply, but keys may not.</details>

**3. Write an expression turning `var.servers` (a list of objects with a `name` field) into a map keyed by name.**
<details><summary>Answer</summary><code>{ for s in var.servers : s.name =&gt; s }</code>. If two servers share a name Terraform errors with "Duplicate object key", which catches the problem early.</details>

**4. What does `...` do in `{ for k, v in x : v.team => k... }`?**
<details><summary>Answer</summary>It switches on grouping mode: values with the same key are collected into a list instead of causing a duplicate key error.</details>

**5. (Architect) You inherit a module with `count = length(var.subnets)` for 40 subnets. How do you migrate to `for_each` safely?**
<details><summary>Answer</summary>Define a stable key for each subnet (for example its name). Change the variable to a map or build a keyed map in locals. Switch to <code>for_each</code> and add one <code>moved</code> block per subnet from <code>subnet[0]</code> to <code>subnet["name"]</code> (generate them with a script). Run plan until it shows only "has moved" and zero creates or destroys, apply in dev first, and keep the moved blocks until all states have applied them.</details>

**6. (Architect) A teammate wants one generic module driven by `map(any)` and `dynamic` blocks so it can configure any resource field. What is your advice?**
<details><summary>Answer</summary>That recreates the provider schema without type safety and without a contract, so errors appear deep inside and the module becomes unreviewable and untestable. Expose a small typed interface for the settings people actually change, use plain blocks, use <code>dynamic</code> only where the count of nested blocks truly varies, and add a deliberate escape hatch (a typed optional input) for known extensions.</details>

---

## 🎤 Interview questions

**Q1. When would you choose `count` over `for_each`?**
<details><summary>Answer</summary>For an on/off switch (<code>count = var.enabled ? 1 : 0</code>) or for truly identical, interchangeable copies where position does not matter. For anything with a name or identity, use <code>for_each</code>.</details>

**Q2. Why does `for_each` reject some values that look fine?**
<details><summary>Answer</summary>Terraform must know the set of instance keys during plan to build the graph. Keys derived from resource attributes that are only known after apply, or sensitive values, are rejected. Derive keys from input and use resource attributes as values.</details>

**Q3. How do you flatten a nested structure (services with lists of ports) into resources?**
<details><summary>Answer</summary>A nested <code>for</code> produces a list of lists of objects, <code>flatten</code> makes it one list, and an outer <code>for</code> converts it to a map with a composite stable key like <code>"${service}-${port}"</code>, which feeds <code>for_each</code>.</details>

**Q4. What is the risk of `try()`?**
<details><summary>Answer</summary>It swallows any error in its first argument, including typos, so wrong values can pass silently. Use it for optional or untrusted input, not as a general error silencer, and prefer typed <code>optional()</code> attributes and validation.</details>

**Q5. When is a `dynamic` block appropriate?**
<details><summary>Answer</summary>When the number of repeated nested blocks comes from data, or to make a single nested block optional (zero or one item). Avoid it for fixed blocks and avoid nesting it deeply or driving it from untyped maps.</details>

**Q6. How do you safely change a `for_each` key in production?**
<details><summary>Answer</summary>Add a <code>moved</code> block from the old instance address to the new one (including module instance addresses), verify the plan shows only "has moved", and keep the block until all states have applied it. Never change keys without checking the plan for <code>-/+</code>.</details>

---

## 📚 Official docs

- `for_each`: https://developer.hashicorp.com/terraform/language/meta-arguments/for_each
- `count`: https://developer.hashicorp.com/terraform/language/meta-arguments/count
- `for` expressions: https://developer.hashicorp.com/terraform/language/expressions/for
- `dynamic` blocks: https://developer.hashicorp.com/terraform/language/expressions/dynamic-blocks
- Type constraints and `optional()`: https://developer.hashicorp.com/terraform/language/expressions/type-constraints
- `templatefile`: https://developer.hashicorp.com/terraform/language/functions/templatefile
- `setproduct`: https://developer.hashicorp.com/terraform/language/functions/setproduct
- `try` and `can`: https://developer.hashicorp.com/terraform/language/functions/try

---

**Previous:** [05 – Advanced module design](../05-advanced-module-design/Readme.md)  |  **Next:** [07 – Lifecycle, dependencies and safe changes](../07-lifecycle-dependencies-and-safe-changes/Readme.md)
