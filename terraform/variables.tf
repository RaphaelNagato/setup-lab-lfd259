variable "project" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  type    = string
  default = "europe-west2"
}

variable "zone" {
  type    = string
  default = "europe-west2-a"
}

variable "machine_type" {
  description = "2 vCPU / 8G memory"
  type        = string
  default     = "e2-standard-2"
}

variable "cp_disk_gb" {
  type    = number
  default = 30
}

variable "worker_disk_gb" {
  type    = number
  default = 20
}

variable "ssh_user" {
  type    = string
  default = "student"
}

variable "public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}
