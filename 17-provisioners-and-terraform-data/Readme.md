# Provisioners and terraform_data  🏗️

Terraform normally talks to APIs and says "make this thing exist". Sometimes you need to **run a command** instead. This module shows how, and why you should do it only as a last resort.

## 🧠 The big idea (real-world analogy)

Think of building a house with a **building contract**.

- The contract lists what must exist: walls, roof, windows. That is normal Terraform.
- Sometimes you also need "after the wall is up, send a person to paint a mark on it". That is a **provisioner**: a one-off job run by a person, not a thing that exists.

| Real world | Terraform |
|---|---|
| The building contract | Your `.tf` files |
| A wall or a roof | A resource |
| A worker sent to do a one-off job | A provisioner |
| A sticky note on the contract | `terraform_data` (a resource that holds a value or hosts a provisioner) |
| "Call me if the job fails" | `on_failure` |

> ⚠️ **Where the analogy breaks:** a painted mark is easy to see on the wall. A command Terraform ran leaves **no record** of what it did. Terraform cannot check it later or undo it. That is why the docs call provisioners a last resort.

## 🤔 Why do we need this?

Most of the time a resource has everything you need. But sometimes:

- A tool has no Terraform provider, and you must call its command line once.
- You must run a script right after a VM is created.
- You need a small "do this when X changes" hook.

Without provisioners you would run those commands by hand, and forget them. With provisioners the command runs in the right order, at the right time. The price: Terraform cannot see inside the command. If it half-works, Terraform's picture of the world is wrong.

## ⚡ In one minute

- A **provisioner** runs a command during `apply` (when a resource is created) or `destroy`.
- `local-exec` runs the command on **your machine**. `remote-exec` runs it **on the new server** over SSH.
- Provisioners only run when the resource is **created** or **destroyed**, not on every apply.
- `terraform_data` is a built-in resource that does nothing by itself. It is the clean place to hang a provisioner.
- `triggers_replace` tells `terraform_data` "run again when this value changes".
- Use provisioners last. Prefer a provider resource, a startup script, or a configuration tool.

## 🧱 What you will build

```
terraform_data "say_hello"  ──► runs echo, writes out/provisioner.log
terraform_data "best_effort" ──► a command that fails, but we ignore it
terraform_data "always_run"  ──► runs on every apply (timestamp trick)
local_file "greeting"        ──► a normal resource, for comparison
```

Everything happens on your laptop. No cloud account is needed.

## 📖 Words you'll see

- **Provisioner**: a block inside a resource that runs a command or script.
- **local-exec**: run a command on the machine where Terraform runs.
- **remote-exec**: run a command on the remote server just created (needs SSH details).
- **terraform_data**: a built-in resource that stores a value and can host provisioners. It replaces the old `null_resource`.
- **self**: inside a provisioner, a way to refer to the resource it is attached to.
- **Taint / replace**: mark a resource so Terraform destroys and rebuilds it on the next apply.

## 🛠️ Before you start

- Terraform installed (`terraform version`).
- A terminal on macOS or Linux. The commands use `echo`, which both have.
- **Cost: free.** Nothing is created in any cloud.

The files for this module are in this folder:

| File | What it holds |
|---|---|
| `versions.tf` | Pins Terraform and the `local` provider |
| `variables.tf` | One variable, `message` |
| `main.tf` | The resources and provisioners |
| `outputs.tf` | Two outputs |

## 🔧 Concept 1: local-exec

```hcl
resource "terraform_data" "say_hello" {
  input            = var.message
  triggers_replace = [var.message]

  provisioner "local-exec" {
    command = "echo 'Created: ${self.input}' >> ${path.module}/out/provisioner.log"
  }
}
```

- `input = var.message` stores a value inside the resource. You can read it later as `.output`.
- `triggers_replace = [var.message]` means: if `message` changes, destroy and re-create this resource. A re-create runs the provisioner again.
- `provisioner "local-exec"` runs a shell command on your machine.
- `command` is the shell command. `${self.input}` fills in the stored value.
- `${path.module}` is the folder of this `.tf` file, so the log lands next to your code.
- `>>` appends to a file, so each run adds a line and you can see the history.

## 🔧 Concept 2: when = destroy

```hcl
provisioner "local-exec" {
  when    = destroy
  command = "echo 'Destroying now' >> ${path.module}/out/provisioner.log"
}
```

- By default a provisioner runs on **create**.
- `when = destroy` makes it run **just before** the resource is deleted.
- Use this for cleanup, like "tell the monitoring tool this server is going away".
- Destroy provisioners may only use `self`, `count.index` and `each.key`. They cannot read other resources or variables, because those may already be gone.

## 🔧 Concept 3: on_failure

```hcl
resource "terraform_data" "best_effort" {
  provisioner "local-exec" {
    command    = "ls /this/path/does/not/exist"
    on_failure = continue
  }
}
```

- `ls` on a missing path fails.
- `on_failure = continue` says "ignore the error, carry on".
- The default is `fail`: the whole apply stops and the resource is marked **tainted** (broken).
- Use `continue` only for optional steps, like a notification.

## 🔧 Concept 4: run every time

```hcl
resource "terraform_data" "always_run" {
  triggers_replace = [timestamp()]

  provisioner "local-exec" {
    command = "echo 'ran at ${timestamp()}' >> ${path.module}/out/always.log"
  }
}
```

- `timestamp()` returns the current time, so it is different on every run.
- A changing value in `triggers_replace` forces a re-create each time, so the command runs each time.
- This also means **every plan shows a change**. That noise hides real changes. Use it sparingly.

## 🔧 Concept 5: remote-exec (read only, we do not run it)

```hcl
resource "google_compute_instance" "vm" {
  # ... VM settings ...

  connection {
    type = "ssh"
    user = "admin"
    host = self.network_interface[0].access_config[0].nat_ip
  }

  provisioner "remote-exec" {
    inline = ["sudo apt-get update"]
  }
}
```

- `connection` tells Terraform how to log in to the new server.
- `remote-exec` then runs the commands over that connection.
- This needs SSH keys and open firewall ports, and it is fragile. For GCP, a `metadata_startup_script` (you will see one in module 21) is simpler and safer.
- This block is a sketch only. It is not in the module files.

## 🔧 Why provisioners are a last resort

| Problem | Why it hurts |
|---|---|
| Not in the plan | `terraform plan` cannot show what the command will do |
| Not in state | Terraform does not know the result, only "it ran" |
| Run once | If the server is changed by hand later, nothing re-runs it |
| Fragile | Network, SSH and shell quirks all cause failures |
| Hidden dependency | The command may need tools installed on your machine |

Better options, in order:
1. A real **resource** from a provider.
2. A **startup script** or cloud-init on the server.
3. A configuration tool or a built image.
4. Only then, a provisioner.

## 🧪 Hands-on

Work inside `17-provisioners-and-terraform-data`.

**Step 1. Initialize.**

```bash
terraform init
```

✅ You should see `Terraform has been successfully initialized!`

**Step 2. Apply with the default message.**

```bash
terraform apply
```

Type `yes` when asked.

✅ You should see four resources created, and lines such as `Provisioning with 'local-exec'...`.

**Step 3. Read the logs.**

```bash
cat out/provisioner.log
cat out/always.log
```

✅ `provisioner.log` has one line: `Created: first run`. `always.log` has one `ran at ...` line.

**Step 4. Apply again with no changes.**

```bash
terraform apply
```

✅ `say_hello` is **not** touched. But `always_run` is replaced again. Check `cat out/always.log`: it now has two lines.

**Step 5. Change the message.**

```bash
terraform apply -var 'message=second run'
cat out/provisioner.log
```

✅ The plan shows `say_hello` must be replaced. The log now has `Created: first run` then `Created: second run`. Also notice the `Destroying now` line between them (the destroy provisioner ran before the replace).

**Step 6. Look at the outputs.**

```bash
terraform output
```

✅ You see `greeting_file` and `stored_message = "second run"`.

**What just happened?** Terraform treats `terraform_data` like any resource. It was created, and the provisioner ran at that moment. When the `triggers_replace` value changed, Terraform destroyed and re-created it, so the destroy provisioner and then the create provisioner both ran. The `best_effort` command failed on every first run, but `on_failure = continue` let the apply finish. Notice that none of the commands appeared in the plan. Only the resource change did.

## 🧹 Clean up

```bash
terraform destroy
```

Type `yes`.

✅ The destroy provisioner runs once more and `out/provisioner.log` ends with another `Destroying now` line. The local files are removed by Terraform, except the log files that your commands created. Delete the folder if you want it clean:

```bash
rm -rf out
```

> 📝 The included `.gitignore` keeps `out/`, state files and `.terraform/` out of git. State files can contain secrets, so never commit them.

## ⚠️ Common mistakes

- **Expecting the provisioner to run every apply.** It only runs on create or destroy. Use `triggers_replace` to force a re-run.
- **Using `timestamp()` everywhere.** Every plan then shows changes, and real changes get lost.
- **Reading other resources in a destroy provisioner.** Only `self` is allowed.
- **Forgetting that a failed provisioner taints the resource.** The next apply destroys and re-creates it.
- **Using `null_resource` in new code.** `terraform_data` is the modern, built-in replacement. It needs no extra provider.
- **Using a provisioner when a resource exists.** Search the provider docs first.

## ✅ Check yourself

1. When does a provisioner run?
2. What is the difference between `local-exec` and `remote-exec`?
3. What does `on_failure = continue` do?
4. Why does `terraform_data` exist?
5. Name two reasons provisioners are a last resort.

<details>
<summary>Answers</summary>

1. When its resource is created (default) or just before it is destroyed (`when = destroy`). Not on every apply.
2. `local-exec` runs on the machine running Terraform. `remote-exec` runs on the new server over SSH or WinRM.
3. It ignores a failed command and lets the apply continue. The default, `fail`, stops the apply and taints the resource.
4. It gives you a built-in resource to hold a value and attach provisioners to, with no extra provider. It replaced `null_resource`.
5. Any two of: not shown in the plan, not tracked in state, only run once, fragile, hard to undo.

</details>

## 📚 Official docs

- [Provisioners](https://developer.hashicorp.com/terraform/language/provisioners)
- [local-exec provisioner](https://developer.hashicorp.com/terraform/language/provisioners/local-exec)
- [remote-exec provisioner](https://developer.hashicorp.com/terraform/language/provisioners/remote-exec)
- [terraform_data resource](https://developer.hashicorp.com/terraform/language/resources/terraform-data)
- [local provider](https://registry.terraform.io/providers/hashicorp/local/latest/docs)

**Next:** [18 – Secrets and sensitive values](../18-secrets-and-sensitive-values/Readme.md)
