# Data Sources  🏗️

## 🧠 The big idea (real-world analogy)

Think of a **library**. A `resource` is like *writing and publishing a new book*. A `data` source is like *looking up a book that is already on the shelf*. You do not change the book. You just read what it says and use it in your own work.

| Analogy | Terraform term |
|---|---|
| Writing a brand new book | **`resource`** block (creates and manages) |
| Looking up a book on the shelf | **`data`** block (only reads) |
| The librarian | **Provider** |
| Quoting a line from the book | Using `data.type.name.attribute` |

> 💡 **Where the analogy breaks:** a library book never changes while you read it. Real things (like an image list in the cloud) can change between two runs. Terraform re-reads data sources each time, so you always get the latest answer.

## 🤔 Why do we need this?

Often the thing you need already exists, and you did not create it with this code:

- The cloud project was made by another team. You need its number.
- A network already exists. You need its name to attach a server to it.
- A config file is shipped with your code and you want to read values from it.
- You want the newest machine image, without hardcoding an ID that goes stale.

Without data sources you would copy and paste these values by hand. They would go out of date, and typos would creep in.

## ⚡ In one minute

- A **data source** reads existing information. It never creates, changes or deletes anything.
- You write it with the `data` keyword: `data "TYPE" "NAME" { ... }`.
- You read it with `data.TYPE.NAME.ATTRIBUTE`.
- Terraform reads data sources during `plan`, so the values are ready before apply.
- Data sources are everywhere in cloud providers (for example, "give me the details of this GCP project").
- In this module we use the `local_file` data source so it works offline and is free.

## 🧱 What you will build

```text
settings.json  --(data "local_file")-->  Terraform
                                            |
                                            v
                                jsondecode() -> local.settings
                                            |
                                            +--> resource "local_file" report.txt
                                            +--> outputs (team, replicas, file_md5)
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| **data source** | A read-only lookup of something that already exists |
| **attribute** | One piece of information, such as `content` |
| **`jsondecode`** | A function that turns JSON text into a Terraform object |
| **`path.module`** | The folder of the current `.tf` file |

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- You know resources, variables, outputs and locals (modules 04 to 06).
- Cost: **free**. Only the `local` provider is used. No cloud account needed.

---

# Resource vs data

| | `resource` | `data` |
|---|---|---|
| Creates things? | Yes | No |
| Changes things? | Yes | No |
| Deleted by `destroy`? | Yes | No (nothing to delete) |
| Address looks like | `local_file.report` | `data.local_file.settings` |

The `data.` prefix is the clue. Always look for it.

# Our first data source

```hcl
data "local_file" "settings" {
  filename = "${path.module}/settings.json"
}

locals {
  settings = jsondecode(data.local_file.settings.content)
}
```

What each line does:

- `data "local_file" "settings"` says: use the `local_file` data source and call it `settings`.
- `filename = "${path.module}/settings.json"` points at a file next to the code. `path.module` is the folder of this `.tf` file, so it works from anywhere.
- `data.local_file.settings.content` is the text inside the file (an attribute the data source gives us).
- `jsondecode(...)` converts the JSON text into an object. Now `local.settings.team` gives `"platform"`.

The file being read:

```json
{
  "team": "platform",
  "region": "us-central1",
  "replicas": 3
}
```

# Using the data

```hcl
resource "local_file" "report" {
  filename = "${path.module}/report.txt"
  content  = <<-EOT
    team: ${local.settings.team}
    region: ${local.settings.region}
    replicas: ${local.settings.replicas}
  EOT
}
```

- `<<-EOT ... EOT` is a **heredoc**: a way to write several lines of text. The `-` removes the leading spaces so you can indent the code nicely.
- Each `${...}` pastes a value we read from the JSON file.

Because the resource depends on the data source, Terraform reads the file first, then writes the report.

# How data sources fit in the plan

- Terraform reads a data source **during plan** whenever it can.
- If its inputs are not known yet (for example it depends on a resource not created yet), the read is **delayed until apply**. You may see `(known after apply)` in the plan.
- If the underlying thing changes (we edit `settings.json`), the next plan sees it and updates the resources that use it.

# What it looks like with a real cloud (read-only example)

You will use these later in the GCP modules. This is only to show the pattern. **Do not run it now**, it needs a GCP project.

```hcl
# Look up details of a project that already exists
data "google_project" "this" {
  project_id = var.project_id
}

# Use what we found
output "project_number" {
  value = data.google_project.this.number
}
```

Same shape as our local example: `data`, a type, a name, some inputs, and attributes to read. Always pass the project through the variable `project_id`. Never hardcode it.

---

## 🧪 Hands-on

1. Go into the folder:

   ```bash
   cd terraform-tutorial/07-data-sources
   ```

2. Initialise:

   ```bash
   terraform init
   ```

   ✅ You should see: `Terraform has been successfully initialized!`

3. Plan:

   ```bash
   terraform plan
   ```

   ✅ You should see: `Plan: 1 to add, 0 to change, 0 to destroy.` Only the report file is new. The data source adds nothing to the count because it creates nothing.

4. Apply:

   ```bash
   terraform apply
   ```

   Type `yes`.

   ✅ You should see `Apply complete! Resources: 1 added` and outputs like `team = "platform"` and `replicas = 3`.

5. Look at the report:

   ```bash
   cat report.txt
   ```

   ✅ You should see the three lines: team, region, replicas.

6. Edit the data. Open `settings.json` and change `"replicas": 3` to `"replicas": 5`. Then:

   ```bash
   terraform apply
   ```

   ✅ You should see `report.txt` marked as replaced or changed, and `replicas = 5` in the outputs.

7. See the data source in state:

   ```bash
   terraform state list
   ```

   ✅ You should see both `data.local_file.settings` and `local_file.report`.

**What just happened?** Terraform read `settings.json` through a data source, decoded the JSON, and used the values to write `report.txt`. When you edited the JSON, the next plan noticed, and Terraform updated only the report. The data source itself created nothing, so there was nothing for it to destroy.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`. ✅ You should see `Destroy complete! Resources: 1 destroyed.` `settings.json` stays, because Terraform only *read* it. If you changed it in step 6, change it back to `3` if you want the original.

## ⚠️ Common mistakes

- **Forgetting the `data.` prefix** when reading. `local_file.settings` looks for a *resource* and fails. Use `data.local_file.settings`.
- **Expecting a data source to create something.** It never does.
- **Reading something that does not exist.** The plan fails with an error such as "file not found". Fix the path or create the thing first.
- **Hardcoding values you could look up.** If a value can be looked up, a data source keeps it fresh.
- **Putting secrets in a file you read with a data source.** The content ends up in state. Keep real secrets out of it.
- **Wrong path.** Use `path.module`, not a path that only works from one folder.

## ✅ Check yourself

1. What keyword starts a data source block?
2. Does `terraform destroy` delete the thing a data source read?
3. How do you reference an attribute of a data source?
4. When does Terraform normally read data sources?
5. Why is `path.module` better than a plain relative path?

<details>
<summary>Answers</summary>

1. `data`.
2. No. A data source only reads. It never owns anything.
3. `data.TYPE.NAME.ATTRIBUTE`, for example `data.local_file.settings.content`.
4. During `plan` (or during apply if its inputs are not known until then).
5. It always points to the folder of the current `.tf` file, so it works no matter where you run the command from.

</details>

## 📚 Official docs

- [Data sources](https://developer.hashicorp.com/terraform/language/data-sources)
- [`jsondecode` function](https://developer.hashicorp.com/terraform/language/functions/jsondecode)
- [`local_file` data source](https://registry.terraform.io/providers/hashicorp/local/latest/docs/data-sources/file)
- [References to values (`path.module`)](https://developer.hashicorp.com/terraform/language/expressions/references)

**Next:** [08 – Expressions, conditionals and for](../08-expressions-conditionals-and-for/Readme.md)
