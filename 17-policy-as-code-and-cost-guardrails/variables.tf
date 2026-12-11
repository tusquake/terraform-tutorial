variable "project_id" {
  description = "A GCP project id. For the policy exercise it is only text: nothing is created."
  type        = string
  default     = "demo-project"
}

variable "region" {
  description = "Region for regional resources."
  type        = string
  default     = "us-central1"
}

variable "billing_account_id" {
  description = "Billing account id for the budget. null skips the budget."
  type        = string
  default     = null
}

variable "project_number" {
  description = "Numeric project number, needed by the budget filter. Only used when billing_account_id is set."
  type        = string
  default     = null
}

variable "monthly_budget_usd" {
  description = "Monthly budget in whole US dollars."
  type        = number
  default     = 50
}
