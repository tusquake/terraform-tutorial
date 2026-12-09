# 1. A plain local_file. No provisioner needed for this.
resource "local_file" "greeting" {
  filename = "${path.module}/out/greeting.txt"
  content  = "hello from terraform\n"
}

# 2. terraform_data is a built-in "do-nothing" resource.
#    It exists so we have something to attach provisioners to.
resource "terraform_data" "say_hello" {
  # When this value changes, Terraform replaces the resource
  # and runs the provisioners again.
  input = var.message

  triggers_replace = [var.message]

  # Runs once, right after the resource is CREATED.
  provisioner "local-exec" {
    command = "echo 'Created: ${self.input}' >> ${path.module}/out/provisioner.log"
  }

  # Runs just BEFORE the resource is destroyed.
  provisioner "local-exec" {
    when    = destroy
    command = "echo 'Destroying now' >> ${path.module}/out/provisioner.log"
  }

  depends_on = [local_file.greeting]
}

# 3. A provisioner that may fail, but must not stop the apply.
resource "terraform_data" "best_effort" {
  provisioner "local-exec" {
    command    = "ls /this/path/does/not/exist"
    on_failure = continue
  }
}

# 4. A "run again every time" trick using a timestamp.
resource "terraform_data" "always_run" {
  triggers_replace = [timestamp()]

  provisioner "local-exec" {
    command = "echo 'ran at ${timestamp()}' >> ${path.module}/out/always.log"
  }

  depends_on = [local_file.greeting]
}
