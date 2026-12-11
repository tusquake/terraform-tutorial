variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Region for the subnet and Cloud NAT."
  type        = string
  default     = "us-central1"
}

variable "location" {
  description = "Cluster location. A zone (us-central1-a) gives a cheaper zonal cluster; a region gives a regional, highly available control plane."
  type        = string
  default     = "us-central1-a"
}

variable "cluster_name" {
  description = "Name of the GKE cluster."
  type        = string
  default     = "tf-prod-gke"
}

variable "deletion_protection" {
  description = "Blocks tear-down and any plan that would replace the cluster. Keep true outside a sandbox."
  type        = bool
  default     = true
}

variable "release_channel" {
  description = "GKE release channel: RAPID, REGULAR, STABLE or EXTENDED."
  type        = string
  default     = "REGULAR"

  validation {
    condition     = contains(["RAPID", "REGULAR", "STABLE", "EXTENDED"], var.release_channel)
    error_message = "release_channel must be RAPID, REGULAR, STABLE or EXTENDED."
  }
}

variable "authorized_networks" {
  description = "CIDR blocks allowed to reach the control plane endpoint, as { display_name = cidr }. Empty means nobody from the internet."
  type        = map(string)
  default     = {}
}

variable "node_machine_type" {
  description = "Node VM size."
  type        = string
  default     = "e2-medium"
}

variable "spot_nodes" {
  description = "Use Spot VMs for the batch pool (cheap, can be reclaimed any time)."
  type        = bool
  default     = true
}

variable "workload_namespace" {
  description = "Kubernetes namespace of the example workload that uses Workload Identity."
  type        = string
  default     = "demo"
}

variable "workload_ksa" {
  description = "Kubernetes service account name of the example workload."
  type        = string
  default     = "demo-app"
}
