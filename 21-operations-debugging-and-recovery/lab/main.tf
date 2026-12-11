terraform {
  required_version = ">= 1.9.0"

  backend "local" {
    path = "lab.tfstate"
  }
}

variable "fail_second_step" {
  description = "Set true to make the second resource fail, so you can practise recovery."
  type        = bool
  default     = false
}

variable "sleep_seconds" {
  description = "How long the second step takes. Use 40 to hold the state lock while you test a second terminal."
  type        = number
  default     = 0
}

# Step 1 always works.
resource "terraform_data" "first" {
  input = "step-one"
}

# Step 2 depends on step 1 and may fail or be slow. Stands in for "a cloud API call".
# Provisioners are a last resort (module 10); here they only simulate a flaky API.
resource "terraform_data" "second" {
  input      = terraform_data.first.output
  depends_on = [terraform_data.first]

  provisioner "local-exec" {
    command = var.fail_second_step ? "echo 'simulated API error' && exit 1" : "sleep ${var.sleep_seconds}"
  }
}

# Step 3 only starts if step 2 worked. After a failure it is simply "not created yet".
resource "terraform_data" "third" {
  input = terraform_data.second.id
}
