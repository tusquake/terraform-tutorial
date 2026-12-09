# Secrets and Sensitive Values  🏗️

Passwords, tokens and keys need extra care in Terraform. This module shows what Terraform hides, what it does **not** hide, and how to avoid leaks.

## 🧠 The big idea (real-world analogy)

Think of a **hotel safe and a guest list**.

- The front desk shows a printed guest list on the wall. Room numbers are fine to show, but the safe code is not.
- You cover the safe code with a sticker. People walking by cannot read it.
- But the hotel manager still keeps the real code in the back office ledger.

| Real world | Terraform |
|---|---|
| Printed list on the wall | Plan and apply output in your terminal |
| Sticker over the safe code | `sensitive = true` |
| The back office ledger | The **state file** |
| Guest gets a code by email only | Passing a secret through `TF_VAR_...` |
| Safe makes its own random code | `random_password` |

> ⚠️ **Where the analogy breaks:** a sticker is on the wall only. In Terraform the sticker hides the value on screen, but the real value is still saved **in plain text in the state file**. Anyone who can read state can read the secret.

## 🤔 Why do we need this?

Without care:

- You paste a password into a `.tf` file, commit it, and now it lives in git history forever.
- CI logs print an API token because the plan shows it.
- A teammate reads the state file and finds every database password.

Terraform gives you tools to reduce this. None of them is magic, so you must know where the real limits are.

## ⚡ In one minute

- `sensitive = true` on a variable or output hides the value in the **terminal**.
- It does **not** encrypt anything. The value is still in state in plain text.
- Never commit secrets or files that hold them. Use `.gitignore`.
- Pass secrets in with environment variables: `TF_VAR_name=...`.
- Let Terraform **generate** secrets with `random_password` so no human ever sees them.
- Protect the state file: private bucket, tight access, encryption (module 14 covers remote state).
- Best of all: keep secrets in a secret manager and read them at run time.

## 🧱 What you will build

```
random_password.db ──► local_sensitive_file (out/db_credentials.txt, mode 0600)
var.api_token (sensitive) ──► local.auth_header ──► local_file (out/auth.txt)
outputs: db_user (shown), db_password (hidden)
```

All local. No cloud needed.

## 📖 Words you'll see

- **Sensitive value**: a value Terraform hides in plan and output.
- **State file**: the file where Terraform remembers what it built (`terraform.tfstate`).
- **Secret manager**: a cloud service built to store secrets, such as Google Secret Manager.
- **Environment variable**: a named value set in your shell, like `TF_VAR_api_token`.
- **Ephemeral value**: a value that is used during a run and never saved to state (newer Terraform feature, mentioned at the end).

## 🛠️ Before you start

- Terraform installed.
- **Cost: free.** Everything is local.
- Files in this folder: `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `.gitignore`.

> 🔐 The token in this module is a made-up demo string. Never put a real secret in any file you save in this tutorial.

## 🔧 Concept 1: sensitive variables

```hcl
variable "api_token" {
  description = "A secret value. Supply it with TF_VAR_api_token."
  type        = string
  sensitive   = true
  default     = "demo-not-a-real-token"
}
```

- `sensitive = true` tells Terraform: never print this value.
- In a plan you will see `(sensitive value)` instead of the text.
- A default is used here only so the demo runs. For a real secret, **leave out the default** and force the caller to provide it.

## 🔧 Concept 2: pass secrets without files

```bash
export TF_VAR_api_token="my-secret-value"
terraform plan
```

- Any env var named `TF_VAR_<variable name>` sets that variable.
- The secret is never written in a file you might commit.
- Shell history can still record it. Many people read it from a password manager or a secret store instead of typing it.

## 🔧 Concept 3: sensitivity spreads

```hcl
locals {
  auth_header = "Bearer ${var.api_token}"
}

resource "local_file" "uses_token" {
  filename = "${path.module}/out/auth.txt"
  content  = local.auth_header
}
```

- `local.auth_header` is built from a sensitive variable, so Terraform treats it as sensitive too.
- The `content` of the file is therefore hidden in the plan.
- If you use a sensitive value in an **output** without marking the output `sensitive = true`, Terraform stops with an error. This stops you from leaking by accident.
- The helper `sensitive(value)` marks any value as sensitive. `nonsensitive(value)` removes the mark. Be very careful with `nonsensitive`.

## 🔧 Concept 4: generate secrets with random_password

```hcl
resource "random_password" "db" {
  length           = 20
  special          = true
  override_special = "!#%*-_"
}
```

- Terraform creates a 20-character password the first time and **keeps** it.
- No person typed it, copied it, or emailed it.
- `override_special` lists the allowed symbols, which helps when an app dislikes some characters.
- The password changes only if you change these settings or replace the resource.
- The result is marked sensitive automatically.

## 🔧 Concept 5: sensitive files and outputs

```hcl
resource "local_sensitive_file" "db_credentials" {
  filename        = "${path.module}/out/db_credentials.txt"
  file_permission = "0600"
  content         = "user=${var.db_user}\npassword=${random_password.db.result}\n"
}
```

- `local_sensitive_file` is like `local_file` but hides `content` in plans.
- `file_permission = "0600"` means only you can read the file.

```hcl
output "db_password" {
  value     = random_password.db.result
  sensitive = true
}
```

- The output shows `<sensitive>` in the terminal.
- To read it on purpose: `terraform output -raw db_password`.

## 🔧 Concept 6: the big limit, state

Open the state file after an apply and search for the word "password". You will see the real value. This is the single most important fact in this module.

What to do about it:

1. Never commit `terraform.tfstate`. The `.gitignore` here already lists it.
2. In a team, use a **remote backend** in a private bucket with tight access (module 14).
3. Give as few people as possible read access to that bucket.
4. Keep real secrets in a secret manager and have the app read them directly, so Terraform never holds them.
5. In newer Terraform versions, **ephemeral values** and write-only arguments keep a value out of state. Check your provider's docs to see if a resource supports them.

## 🔧 A .gitignore for secrets

```
.terraform/
*.tfstate
*.tfstate.*
*.tfvars
!example.tfvars
out/
```

- Variable files often hold secrets, so ignore them.
- `!example.tfvars` keeps a fake sample file that is safe to commit.

## 🧪 Hands-on

Work inside `18-secrets-and-sensitive-values`.

**Step 1. Initialize.**

```bash
terraform init
```

✅ `Terraform has been successfully initialized!`

**Step 2. Plan and watch what is hidden.**

```bash
terraform plan
```

✅ The plan shows `(sensitive value)` for the password, the file contents and the token. It does **not** print them.

**Step 3. Apply.**

```bash
terraform apply
```

Type `yes`.

✅ Three or four resources created. The output shows `db_password = <sensitive>`.

**Step 4. Read the hidden output on purpose.**

```bash
terraform output -raw db_password
```

✅ A 20-character random password prints.

**Step 5. Check the file permissions.**

```bash
ls -l out/
```

✅ `db_credentials.txt` starts with `-rw-------` (only you can read it).

**Step 6. Look in the state file.**

```bash
grep -n "password" terraform.tfstate | head
```

✅ You can see the real password in plain text. This proves the sticker only covers the terminal.

**Step 7. Pass the token the safe way.**

```bash
export TF_VAR_api_token="another-demo-value"
terraform apply
```

✅ The file `out/auth.txt` is updated, and the plan still shows `(sensitive value)`.

**What just happened?** `sensitive = true` changed only what Terraform **prints**. The real values were used to build files and were saved in state. Terraform spread the sensitive mark from the variable to the local value to the file content, so nothing leaked into the plan. The `random_password` was made once and reused on later applies, which is why it did not change.

## 🧹 Clean up

```bash
unset TF_VAR_api_token
terraform destroy
rm -rf out terraform.tfstate terraform.tfstate.backup
```

✅ Resources destroyed. Deleting the state files also removes the plain-text password from your disk.

## ⚠️ Common mistakes

- **Thinking `sensitive = true` encrypts.** It only hides output. State holds the real value.
- **Committing a variable file with secrets.** Ignore it in `.gitignore`.
- **Putting a secret as a `default` in a real project.** Anyone reading the code sees it.
- **Using `nonsensitive()` to "fix" an error.** The error was protecting you. Fix the cause instead.
- **Printing secrets in CI.** Even with masking, avoid `echo` of any secret.
- **Sharing a state file by email or chat.** Treat it as a secret file.

## ✅ Check yourself

1. What does `sensitive = true` do?
2. Where is a sensitive value still visible in plain text?
3. How can you pass a secret into Terraform without writing it in a file?
4. Why is `random_password` better than typing a password?
5. How do you read a sensitive output on purpose?

<details>
<summary>Answers</summary>

1. It hides the value in plan, apply and output text in the terminal.
2. In the state file.
3. Set an environment variable named `TF_VAR_<name>`, for example `TF_VAR_api_token`.
4. No human sees or reuses it, and it is strong and random. Terraform keeps it consistent between runs.
5. `terraform output -raw <name>` (or `terraform output -json`).

</details>

## 📚 Official docs

- [Protect sensitive input variables](https://developer.hashicorp.com/terraform/tutorials/configuration-language/sensitive-variables)
- [Sensitive data in state](https://developer.hashicorp.com/terraform/language/state/sensitive-data)
- [Input variables](https://developer.hashicorp.com/terraform/language/values/variables)
- [Ephemeral values](https://developer.hashicorp.com/terraform/language/manage-sensitive-data/ephemeral)
- [random_password resource](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password)
- [local_sensitive_file resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/sensitive_file)

**Next:** [19 – GCP: getting started, auth and project](../19-gcp-getting-started-auth-and-project/Readme.md)
