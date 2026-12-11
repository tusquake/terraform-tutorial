terraform {
  required_version = ">= 1.9"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# ---- A tiny dependency chain: pet -> file -> output -------------------
resource "random_pet" "name" {
  length = 2
}

resource "local_file" "note" {
  filename = "${path.module}/out/note.txt"
  content  = "Hello from ${random_pet.name.id}\n"
}

# ---- Five independent "slow jobs" to watch parallelism ----------------
# Each one sleeps for var.job_seconds. They have no edges between them,
# so Terraform can run them at the same time.
variable "job_seconds" {
  description = "How long each fake slow job sleeps."
  type        = number
  default     = 2
}

resource "terraform_data" "slow_job" {
  count = 5

  input = "job-${count.index}"

  provisioner "local-exec" {
    command = "sleep ${var.job_seconds}"
  }
}

# ---- One resource that must wait for all the jobs ---------------------
resource "terraform_data" "after_jobs" {
  input = "done: ${join(",", terraform_data.slow_job[*].input)}"
}

output "pet_name" {
  description = "Value that exists only after random_pet is applied."
  value       = random_pet.name.id
}

output "note_path" {
  value = local_file.note.filename
}
