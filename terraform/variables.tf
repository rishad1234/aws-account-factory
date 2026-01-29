# ============================================
# Variables
# ============================================

variable "aws_region" {
  description = "AWS region for the provider"
  type        = string
  default     = "us-east-1"
}

variable "users" {
  description = "List of IAM usernames to create"
  type        = list(string)
  # Populated from terraform.tfvars (generated from .env)
}

variable "create_login_profile" {
  description = "Whether to create console login profile for users"
  type        = bool
  default     = true
}

variable "create_access_keys" {
  description = "Whether to create programmatic access keys for users"
  type        = bool
  default     = false
}

variable "policy_arn" {
  description = "IAM policy ARN to attach to all users"
  type        = string
  default     = "arn:aws:iam::aws:policy/PowerUserAccess"
}

variable "password_length" {
  description = "Length of the generated password"
  type        = number
  default     = 16
}

variable "password_reset_required" {
  description = "Whether users must reset password on first login"
  type        = bool
  default     = true
}
