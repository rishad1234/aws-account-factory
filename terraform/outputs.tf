# ============================================
# Outputs
# ============================================

# AWS Account ID
data "aws_caller_identity" "current" {}

output "account_id" {
  description = "AWS Account ID where users were created"
  value       = data.aws_caller_identity.current.account_id
}

# Console login URL
output "console_login_url" {
  description = "AWS Console login URL for IAM users"
  value       = "https://${data.aws_caller_identity.current.account_id}.signin.aws.amazon.com/console"
}

# List of created users
output "created_users" {
  description = "List of created IAM usernames"
  value       = [for user in aws_iam_user.users : user.name]
}

# User ARNs
output "user_arns" {
  description = "Map of username to IAM ARN"
  value       = { for user in aws_iam_user.users : user.name => user.arn }
}

# Initial passwords (sensitive)
output "user_passwords" {
  description = "Initial passwords for each user (sensitive)"
  value       = { for k, v in aws_iam_user_login_profile.users : k => v.password }
  sensitive   = true
}

# Access keys (if created)
output "access_keys" {
  description = "Access key IDs for each user (if created)"
  value       = { for k, v in aws_iam_access_key.users : k => v.id }
}

output "secret_access_keys" {
  description = "Secret access keys for each user (if created) - sensitive"
  value       = { for k, v in aws_iam_access_key.users : k => v.secret }
  sensitive   = true
}

# Policy attached
output "attached_policy" {
  description = "Policy ARN attached to all users"
  value       = var.policy_arn
}
