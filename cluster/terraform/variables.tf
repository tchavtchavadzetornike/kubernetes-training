variable "aws_profile" {
  description = "AWS CLI SSO profile of the company account (<AWS_ACCOUNT_ID>)"
  type        = string
  default     = "AWSAdministratorAccess-<AWS_ACCOUNT_ID>"
}

variable "region" {
  type    = string
  default = "eu-central-1"
}

variable "project" {
  type    = string
  default = "kube-training"
}

variable "kubernetes_version" {
  type    = string
  default = "1.37"
}

variable "node_instance_type" {
  description = "amd64 only - the training images (ikirakosyan/demo_*) have no arm64 build"
  type        = string
  default     = "t3.xlarge" # 4 vCPU / 16 GiB, ~6 students per node
}

variable "students" {
  description = "Namespace name per participant (lowercase a-z 0-9 -). Each gets an own namespace + kubeconfig."
  type        = list(string)

  validation {
    condition     = alltrue([for s in var.students : can(regex("^[a-z0-9]([a-z0-9-]{0,40}[a-z0-9])?$", s))])
    error_message = "Student names must be lowercase a-z, 0-9 and '-'."
  }
}
