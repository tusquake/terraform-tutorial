# Remote State on GCS and Locking  🏗️

## 🧠 The big idea (real-world analogy)

Picture a **shared whiteboard in an office** instead of a notebook in your own bag. Everyone can read the same board. When someone is writing on it, they hang a **"Do not disturb" sign** on the door so nobody else writes at the same time. And a camera keeps old photos of the board, so you can look back at yesterday's version.

| Analogy | Terraform / GCP term |
|---|---|
| The shared whiteboard | **Remote state file** in a **GCS bucket** |
| Your own notebook in your bag | Local `terraform.tfstate` |
| The "do not disturb" sign | **State lock** |
| Old photos of the board | **Object versioning** on the bucket |
| The room that holds the board | **The bucket** (made once, by hand or by a small bootstrap config) |

> 💡 **Where the analogy breaks:** the room itself must exist *before* you can hang a whiteboard in it. The bucket that stores state cannot be created by the config that uses it. This "chicken and egg" problem is called **bootstrapping**.

## 🤔 Why do we need this?

Local state works for you alone. In a team it breaks:

- Your teammate cannot see your state, so they create duplicates.
- Two people run `apply` at once and the state is corrupted.
- Your laptop dies and the state is gone.
- A bad apply happens and there is no old copy to go back to.
- CI/CD pipelines (module 25) have no laptop to read state from.

A remote backend gives **one shared, locked, versioned** state.

## ⚡ In one minute

- A **backend** decides where state is stored. The `gcs` backend stores it in a Google Cloud Storage bucket.
- GCS has **native locking**. Terraform writes a small lock file next to the state, so no extra database is needed.
- Turn on **bucket versioning** so every old state version is kept.
- The `backend` block **cannot use variables**. Bucket names are written out.
- You create the bucket first (bootstrap), then point the main config at it, then run `terraform init -migrate-state`.
- Use **one `prefix` per config** so different projects do not overwrite each other.

## 🧱 What you will build

```text
Step A: bootstrap/ config  ──creates──►  GCS bucket (versioning ON)

Step B: main config  ──state stored in──►  gs://<bucket>/tutorial/14-remote-state/default.tfstate
                                           gs://<bucket>/tutorial/14-remote-state/default.tflock (while locked)
```

Files in this module:

```text
14-remote-state-gcs-and-locking/
├── bootstrap/            <- creates the bucket (uses the google provider)
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
├── main.tf               <- the "real" config (a harmless random name)
└── backend.tf.example    <- copy to backend.tf and edit
```

## 📖 Words you'll see

| Word | Plain meaning |
|---|---|
| Backend | The place where state lives |
| GCS | Google Cloud Storage (buckets of files) |
| Bootstrap | Creating the thing that all later things depend on |
| Lock | A marker that says "someone is changing state right now" |
| Versioning | Keep old copies of every file when it changes |
| Prefix | A folder-like path inside the bucket |
| Migrate | Move existing local state into the new backend |

## 🛠️ Before you start

- Finish modules 11 to 13.
- A **GCP sandbox project**. Modules 19 to 22 cover GCP setup in detail. For now you need to be signed in with `gcloud auth application-default login` and know your **project ID**.
- **Cost:** a bucket holding a few kilobytes of state costs a tiny amount (pennies at most). **Small cost, destroy at the end.**
- Never paste credentials or key files into your code. Application Default Credentials from `gcloud` are enough.
- Use your project ID in place of `YOUR-PROJECT-ID` below. Do not commit it if your project is private.

---

# Concept 1: the backend block

```hcl
terraform {
  backend "gcs" {
    bucket = "YOUR-PROJECT-ID-tfstate"
    prefix = "tutorial/14-remote-state"
  }
}
```

- `backend "gcs"` says "store state in Google Cloud Storage".
- `bucket` is the bucket name. It must already exist.
- `prefix` is a folder path in the bucket. State is saved as `<prefix>/<workspace>.tfstate`. With no workspace chosen, the name is `default.tfstate`.

> ⚠️ **No variables allowed here.** Terraform reads the backend block *before* it evaluates variables. You must type the bucket name. To avoid retyping, many teams use a **partial config**: leave `bucket` out and pass it at init time with `terraform init -backend-config="bucket=..."`.

---

# Concept 2: locking, natively

When you run `plan` or `apply`, Terraform creates a lock object in the bucket (a `.tflock` file next to the state). It uses a "create only if it does not exist" write. If it already exists, someone else holds the lock.

What you see if someone else is mid-apply:

```text
Error: Error acquiring the state lock
Lock Info:
  ID:        1700000000000000
  Operation: OperationTypeApply
  Who:       alex@laptop
```

- This is **good**. It stopped two applies from fighting.
- Wait for the other person to finish. If a run crashed and left a stale lock, use `terraform force-unlock LOCK_ID`. Only do this when you are **sure** nobody is running.

> 💡 You do **not** need a separate lock table (like some other clouds). GCS handles locking itself.

---

# Concept 3: versioning

Versioning keeps every older copy of the state file.

```hcl
resource "google_storage_bucket" "tfstate" {
  name     = var.bucket_name
  location = var.region

  versioning {
    enabled = true
  }

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
}
```

What each setting does:

- `versioning { enabled = true }` keeps old versions. If a bad apply damages state, you can restore an earlier version.
- `uniform_bucket_level_access = true` means access is controlled by IAM only. It is simpler and safer.
- `public_access_prevention = "enforced"` makes sure the bucket can never be public.
- `force_destroy = true` lets `terraform destroy` delete the bucket even if it holds files. **Fine for a tutorial. In a real project, set it to `false`.**

---

# Concept 4: who may touch the state

The bucket holds sensitive data. Give access to as few people as possible.

- A person or CI service account needs the role **Storage Object Admin** (`roles/storage.objectAdmin`) on this bucket.
- Do not give it to everyone in the project.
- Never make the bucket public.

---

# Concept 5: the bootstrap pattern

```text
1. bootstrap/  (local state)  creates the bucket
2. main config (remote state) uses the bucket
```

The bootstrap config keeps its own state **locally** (it is tiny and rarely changes). Everything else uses the bucket. Some teams also move the bootstrap state into the bucket afterwards, under a different prefix.

---

## 🧪 Hands-on

> Replace `YOUR-PROJECT-ID` with your sandbox project ID. Bucket names must be **globally unique**. Using `<project-id>-tfstate` usually works.

**1. Sign in with Application Default Credentials.**

```bash
gcloud auth application-default login
gcloud config set project YOUR-PROJECT-ID
```

✅ You should see a message that credentials were saved. Never copy that file anywhere.

**2. Create the bucket with the bootstrap config.**

```bash
cd terraform-tutorial/14-remote-state-gcs-and-locking/bootstrap
terraform init
terraform apply -var="project_id=YOUR-PROJECT-ID" -var="bucket_name=YOUR-PROJECT-ID-tfstate"
```

Type `yes`.

✅ You should see `Apply complete! Resources: 1 added.` and `bucket_name = "YOUR-PROJECT-ID-tfstate"`.

**3. Check versioning is on.**

```bash
gcloud storage buckets describe gs://YOUR-PROJECT-ID-tfstate --format="value(versioning_enabled)"
```

✅ You should see `True`.

**4. Create local state first, so you can see a migration.** Go to the main config and apply with local state:

```bash
cd ..
terraform init
terraform apply
```

Type `yes`.

✅ You should see `random_pet.demo` created and a `terraform.tfstate` file on disk.

**5. Switch on the remote backend.**

```bash
cp backend.tf.example backend.tf
```

Open `backend.tf` and replace `YOUR-PROJECT-ID-tfstate` with your bucket name. Then:

```bash
terraform init -migrate-state
```

Type `yes` when asked to copy the state.

✅ You should see `Successfully configured the backend "gcs"!` and that existing state was copied.

**6. Confirm the state is in the bucket.**

```bash
gcloud storage ls gs://YOUR-PROJECT-ID-tfstate/tutorial/14-remote-state/
terraform state list
```

✅ You should see `default.tfstate` in the bucket and `random_pet.demo` in the list.

> **What just happened?** Terraform copied your local state into the bucket. From now on it reads and writes state there, and takes a lock each time. Your local `terraform.tfstate` is now just an old copy.

**7. Make a change and see a new version.**

```bash
terraform apply -replace=random_pet.demo
gcloud storage ls --all-versions gs://YOUR-PROJECT-ID-tfstate/tutorial/14-remote-state/default.tfstate
```

Type `yes` at the apply.

✅ You should see two or more versions of `default.tfstate` listed, each with a different generation number.

> **What just happened?** Every state change makes a new object version. If something goes wrong you can restore an older one.

**8. (Optional) See the lock.** Open two terminals in this folder. In the first run `terraform apply` and wait at the `yes` prompt. In the second run `terraform plan`.

✅ You should see `Error acquiring the state lock` in the second terminal. Answer `no` in the first one to release it.

## 🧹 Clean up

Destroy the main config first, then the bucket.

```bash
terraform destroy
rm -f backend.tf terraform.tfstate terraform.tfstate.backup
cd bootstrap
terraform destroy -var="project_id=YOUR-PROJECT-ID" -var="bucket_name=YOUR-PROJECT-ID-tfstate"
```

✅ You should see `Destroy complete!` twice. If the bucket destroy fails, the bucket may hold files. This tutorial sets `force_destroy = true`, so it should work.

> You must destroy the main config **before** the bucket, otherwise Terraform loses its state home.

## ⚠️ Common mistakes

- **Using a variable inside the `backend` block.** It is not allowed. Type the value or use `-backend-config`.
- **Bucket name taken.** Bucket names are global. Add your project ID to make it unique.
- **Forgetting versioning.** Without it, a corrupted state cannot be rolled back.
- **Two configs with the same `prefix`.** They overwrite each other's state. Give each its own prefix.
- **Force-unlocking while someone is really running.** That can corrupt state. Check first.
- **Making the bucket public or sharing it widely.** State holds secrets.
- **Deleting the bucket before destroying the stack that uses it.** You lose the state.
- **Committing `.tfstate` or `backend.tf` with real names** to a public repo.

## ✅ Check yourself

1. Name three problems that local state causes for a team.
2. Why can the `backend` block not use variables?
3. How does the `gcs` backend lock state?
4. What does bucket versioning give you?
5. Why does the state bucket need to be created by a separate bootstrap step?
6. What command moves existing local state into a new backend?

<details>
<summary>Answers</summary>

1. Teammates cannot see it, two people can apply at once, and a lost laptop means lost state. (No history is another.)
2. Terraform needs the backend before it can evaluate variables.
3. It writes a lock object (a `.tflock` file) next to the state using a write that only succeeds if the object does not already exist.
4. Every older copy of the state is kept, so you can restore a good one.
5. A bucket cannot store its own state before it exists (chicken and egg).
6. `terraform init -migrate-state`.

</details>

## 📚 Official docs

- [GCS backend](https://developer.hashicorp.com/terraform/language/backend/gcs)
- [Backends overview](https://developer.hashicorp.com/terraform/language/backend)
- [State locking](https://developer.hashicorp.com/terraform/language/state/locking)
- [terraform force-unlock](https://developer.hashicorp.com/terraform/cli/commands/force-unlock)
- [google_storage_bucket resource](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket)

**Next:** [15 – Workspaces and environments](../15-workspaces-and-environments/Readme.md)
