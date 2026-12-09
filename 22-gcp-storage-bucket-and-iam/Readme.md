# GCP: Storage Bucket and IAM  🏗️

A bucket is where you keep files in GCP. IAM decides who may touch them. This module builds both, safely.

## 🧠 The big idea (real-world analogy)

Think of **a storage unit facility with a guest list**.

- The **unit** (bucket) has a **globally unique number**. No two customers in the world share one.
- The **manager's list** (IAM) says who may enter and what they may do: look only, or add and remove boxes.
- The **front gate sign** (public access prevention) says: nobody walks in off the street.
- A **cleaning rule** says "throw away boxes older than 30 days" (lifecycle rule).

| Real world | Terraform / GCP |
|---|---|
| A storage unit | `google_storage_bucket` |
| A globally unique unit number | The bucket name (plus a random suffix) |
| A box inside | An **object** (`google_storage_bucket_object`) |
| One line on the guest list | `google_storage_bucket_iam_member` |
| "Look only" access | `roles/storage.objectViewer` |
| "No walk-ins" sign | `public_access_prevention = "enforced"` |
| "Toss boxes after 30 days" | `lifecycle_rule` |

> ⚠️ **Where the analogy breaks:** a real storage unit has a limited size. A bucket has no size limit, and you pay for what you store. Also, one wrong IAM line can make a bucket public to the whole internet.

## 🤔 Why do we need this?

Without code:

- Bucket names collide (`bucket name already exists`), because they are global.
- Someone sets a bucket public "just for a minute" and forgets.
- Old files pile up and cost money.
- Nobody can answer "who has access to this?".

Terraform records the bucket, its safety settings and its access list in one reviewable place.

## ⚡ In one minute

- A bucket name must be **unique in all of Google Cloud**. Add a random suffix to avoid clashes.
- `uniform_bucket_level_access = true` means access is controlled by IAM only. This is the modern, simpler way.
- `public_access_prevention = "enforced"` blocks public access, even by mistake.
- **Versioning** keeps old copies of a file when you overwrite or delete it.
- A **lifecycle rule** deletes or moves old objects automatically.
- Use `google_storage_bucket_iam_member` to add one grant without touching others.
- `force_destroy = true` lets `terraform destroy` delete a bucket that still has files.

## 🧱 What you will build

```
random_id (suffix)
    │
    ▼
bucket: tf-learning-<project>-<suffix>   (versioning, 30-day cleanup, no public access)
    ├── object: hello.txt
    └── IAM: service account "tf-bucket-reader" → roles/storage.objectViewer
```

Seven resources: two APIs, random suffix, bucket, service account, IAM grant, object.

## 📖 Words you'll see

- **Bucket**: a container for files in Cloud Storage.
- **Object**: one file stored in a bucket.
- **IAM member / role / binding**: who (member), what they can do (role), and the pair together.
- **Storage class**: price tier. `STANDARD` is for files you use often.
- **Versioning**: keeping older versions of an object.
- **Lifecycle rule**: an automatic action (like delete) when a condition is met (like age).
- **Uniform bucket-level access**: only IAM controls access, not per-file lists.

## 🛠️ Before you start

- Modules 19 to 21 done (ADC login, `project_id`).
- **Cost: tiny.** A few bytes of storage costs a fraction of a cent. Destroy at the end anyway.
- The `random` provider is used for the name suffix (pinned to `~> 3.6`).

## 🔧 Concept 1: a globally unique name

```hcl
resource "random_id" "suffix" {
  byte_length = 3
}

resource "google_storage_bucket" "data" {
  name = "${var.bucket_prefix}-${var.project_id}-${random_id.suffix.hex}"
  # ...
}
```

- `random_id` creates 3 random bytes. `.hex` turns them into 6 characters like `a1b2c3`.
- The name joins prefix, project ID and suffix with dashes.
- The random value is created once and **kept in state**, so the name stays the same on later runs.
- Bucket names must be lowercase letters, numbers, dashes, and 3 to 63 characters.

## 🔧 Concept 2: safe bucket settings

```hcl
  location      = var.region
  storage_class = "STANDARD"

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
```

- `location` can be a region (cheaper, one place) or a multi-region like `US`.
- `uniform_bucket_level_access = true` turns off old-style per-object permissions.
- `public_access_prevention = "enforced"` blocks `allUsers` from ever being granted access.
- `force_destroy = true` is good for learning. For real data, leave it `false` so a mistaken destroy cannot erase files.

## 🔧 Concept 3: versioning and lifecycle

```hcl
  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      age = 30
    }
    action {
      type = "Delete"
    }
  }
```

- With versioning on, overwriting `hello.txt` keeps the old copy as a hidden version.
- The lifecycle rule deletes objects older than 30 days. Because versioning is on, it also removes old versions this way.
- Rules like this stop forgotten data from costing money forever.

## 🔧 Concept 4: IAM, three flavors

GCP IAM resources come in three kinds. Pick carefully.

| Resource | What it does | Risk |
|---|---|---|
| `..._iam_policy` | Replaces the **whole** policy | Can lock everyone out |
| `..._iam_binding` | Owns **all members of one role** | Removes members you did not list |
| `..._iam_member` | Adds **one member to one role** | Safe, leaves others alone |

We use the safe one:

```hcl
resource "google_storage_bucket_iam_member" "reader" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.reader.email}"
}
```

- `bucket` is the bucket to protect.
- `role` is the permission set. `objectViewer` can list and read objects, nothing more.
- `member` must have a prefix: `serviceAccount:`, `user:`, `group:` or `domain:`.

Use the **least role** that does the job. Avoid `roles/storage.admin` unless needed.

## 🔧 Concept 5: putting a file in

```hcl
resource "google_storage_bucket_object" "hello" {
  name    = "hello.txt"
  bucket  = google_storage_bucket.data.name
  content = "hello from terraform"
}
```

- `name` is the object's path inside the bucket.
- `content` is the text. For a real file use `source = "path/to/file"` instead.
- Terraform uploads it on apply and deletes it on destroy.

## 🧪 Hands-on

Work inside `22-gcp-storage-bucket-and-iam`.

**Step 1. Set the project and initialize.**

```bash
export TF_VAR_project_id="YOUR_PROJECT_ID"
terraform init
```

✅ `Installed hashicorp/google` and `hashicorp/random`, then `successfully initialized`.

**Step 2. Plan.**

```bash
terraform plan
```

✅ `Plan: 7 to add, 0 to change, 0 to destroy.` The bucket name shows as `(known after apply)` because the random suffix does not exist yet.

**Step 3. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ `Apply complete! Resources: 7 added.` with `bucket_name`, `bucket_url` (`gs://...`) and `reader_service_account`.

**Step 4. List the bucket and read the file.**

```bash
BUCKET=$(terraform output -raw bucket_name)
gcloud storage ls "gs://$BUCKET"
gcloud storage cat "gs://$BUCKET/hello.txt"
```

✅ You see `gs://.../hello.txt` and then `hello from terraform`.

**Step 5. Check the IAM list.**

```bash
gcloud storage buckets get-iam-policy "gs://$BUCKET"
```

✅ The output contains `roles/storage.objectViewer` with your `tf-bucket-reader` service account.

**Step 6. Prove versioning works.**

Change `content` in `main.tf` to `"hello again"` and run:

```bash
terraform apply
gcloud storage ls --all-versions "gs://$BUCKET/hello.txt"
```

✅ Two versions of `hello.txt` are listed (old and new).

**What just happened?** Terraform made a unique bucket name, built a locked-down bucket, created an identity that is allowed only to **read**, and uploaded a file. Because you used `iam_member`, adding this grant could never remove anyone else's access.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`.

✅ `Destroy complete! Resources: 7 destroyed.` `force_destroy = true` removed the bucket even though it held files and old versions.

## ⚠️ Common mistakes

- **A fixed bucket name.** It is probably taken already. Add a random suffix.
- **Using `iam_binding` or `iam_policy` without knowing the effect.** They can remove other people's access. Prefer `iam_member`.
- **Forgetting the `serviceAccount:` prefix in `member`.** The apply fails.
- **Granting `allUsers`.** This makes the bucket public. `public_access_prevention` blocks it, which is the point.
- **Leaving `force_destroy = true` on real data.** One destroy erases everything.
- **Forgetting to enable the API.** The bucket call fails with a `403` about `storage.googleapis.com`.
- **A new service account used right away in IAM can fail once.** GCP is slow to spread new identities. Run apply again.

## ✅ Check yourself

1. Why must a bucket name be unique, and how do we make it so?
2. What is the difference between `iam_member` and `iam_binding`?
3. What does `public_access_prevention = "enforced"` do?
4. What is a lifecycle rule for?
5. What does `force_destroy` change?

<details>
<summary>Answers</summary>

1. Bucket names are global across all of Google Cloud. We add a random suffix with `random_id`.
2. `iam_member` adds one member to one role and leaves others alone. `iam_binding` owns the whole member list of a role and removes members not listed.
3. It stops any grant that would make the bucket public to the internet.
4. To automatically delete or move objects when a condition, such as age, is met.
5. It lets `terraform destroy` delete a bucket that still has objects in it.

</details>

## 📚 Official docs

- [google_storage_bucket](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket)
- [google_storage_bucket_iam](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket_iam)
- [google_storage_bucket_object](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket_object)
- [random_id resource](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/id)
- [Terraform resource behavior](https://developer.hashicorp.com/terraform/language/resources/behavior)

**Next:** [23 – GCP: GKE cluster](../23-gcp-gke-cluster/Readme.md)
