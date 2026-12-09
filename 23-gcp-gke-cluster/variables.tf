variable "project_id" {
  description = "Your GCP sandbox project ID (not the name, not the number)."
  type        = string
}

variable "region" {
  description = "Region for regional resources."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone for the zonal cluster. A zonal cluster is cheaper than a regional one."
  type        = string
  default     = "us-central1-a"
}

variable "cluster_name" {
  description = "Name of the GKE cluster."
  type        = string
  default     = "tf-learning-gke"
}

variable "node_count" {
  description = "Number of nodes in the node pool."
  type        = number
  default     = 1
}

variable "machine_type" {
  description = "Node VM size."
  type        = string
  default     = "e2-medium"
}
