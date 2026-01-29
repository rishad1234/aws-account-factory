# ============================================
# IAM Users
# ============================================

locals {
  prefix = "craftsmen"
  tags = {
    Project     = "craftsmen-training-2026"
    ManagedBy   = "Terraform"
    Environment = "training"
  }
}

# Account password policy
resource "aws_iam_account_password_policy" "strict" {
  minimum_password_length        = 12
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90
  password_reuse_prevention      = 3
  hard_expiry                    = false
}

# Create IAM users
resource "aws_iam_user" "users" {
  for_each = toset(var.users)

  name          = each.value
  force_destroy = true

  tags = merge(local.tags, {
    Name = each.value
  })
}

# ============================================
# IAM Group for Trainees
# ============================================

resource "aws_iam_group" "trainees" {
  name = "${local.prefix}-trainees-2026"
}

# Add all users to the group
resource "aws_iam_group_membership" "trainees" {
  name  = "${local.prefix}-trainees-2026-membership"
  group = aws_iam_group.trainees.name
  users = [for user in aws_iam_user.users : user.name]
}

# Generate random passwords for each user
resource "random_password" "user_passwords" {
  for_each = toset(var.users)

  length           = var.password_length
  special          = true
  override_special = "!@#$%^&*"
}

# Create login profiles (console access)
resource "aws_iam_user_login_profile" "users" {
  for_each = var.create_login_profile ? toset(var.users) : toset([])

  user                    = aws_iam_user.users[each.value].name
  password_length         = var.password_length
  password_reset_required = var.password_reset_required

  lifecycle {
    ignore_changes = [password_length, password_reset_required]
  }
}

# Create access keys (programmatic access) - optional
resource "aws_iam_access_key" "users" {
  for_each = var.create_access_keys ? toset(var.users) : toset([])

  user = aws_iam_user.users[each.value].name
}

# Attach PowerUserAccess to group
resource "aws_iam_group_policy_attachment" "power_user" {
  group      = aws_iam_group.trainees.name
  policy_arn = var.policy_arn
}

# Deny expensive services policy
resource "aws_iam_policy" "deny_expensive_services" {
  name        = "${local.prefix}-DenyExpensiveServices"
  description = "Deny access to expensive AWS services not in the training curriculum"

  tags = local.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DenyExpensiveServices"
        Effect = "Deny"
        Action = [
          # AI/ML Services
          "sagemaker:*",
          "bedrock:*",
          
          # Data Warehouse / Big Data
          "redshift:*",
          "redshift-serverless:*",
          "elasticmapreduce:*",
          "glue:*",
          
          # Search / Analytics
          "es:*",
          "opensearch:*",
          
          # Databases (not in curriculum - using DynamoDB)
          "rds:*",
          "elasticache:*",
          "neptune:*",
          "docdb:*",
          
          # Kubernetes (using Fargate instead)
          "eks:*"
        ]
        Resource = "*"
      },
      {
        Sid    = "DenyExpensiveEC2Instances"
        Effect = "Deny"
        Action = [
          "ec2:RunInstances"
        ]
        Resource = "arn:aws:ec2:*:*:instance/*"
        Condition = {
          "ForAnyValue:StringNotLike" = {
            "ec2:InstanceType" = [
              "t2.*",
              "t3.*",
              "t3a.*"
            ]
          }
        }
      }
    ]
  })
}

# Attach deny policy to group
resource "aws_iam_group_policy_attachment" "deny_expensive" {
  group      = aws_iam_group.trainees.name
  policy_arn = aws_iam_policy.deny_expensive_services.arn
}

# Allow users to manage their own credentials
resource "aws_iam_policy" "self_manage" {
  name        = "${local.prefix}-IAMUserSelfManage"
  description = "Allow users to manage their own password, MFA, and access keys"

  tags = local.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowViewAccountInfo"
        Effect = "Allow"
        Action = [
          "iam:GetAccountPasswordPolicy",
          "iam:ListVirtualMFADevices"
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowManageOwnPasswords"
        Effect = "Allow"
        Action = [
          "iam:ChangePassword",
          "iam:GetUser"
        ]
        Resource = "arn:aws:iam::*:user/$${aws:username}"
      },
      {
        Sid    = "AllowManageOwnAccessKeys"
        Effect = "Allow"
        Action = [
          "iam:CreateAccessKey",
          "iam:DeleteAccessKey",
          "iam:ListAccessKeys",
          "iam:UpdateAccessKey",
          "iam:GetAccessKeyLastUsed"
        ]
        Resource = "arn:aws:iam::*:user/$${aws:username}"
      },
      {
        Sid    = "AllowManageOwnMFA"
        Effect = "Allow"
        Action = [
          "iam:CreateVirtualMFADevice",
          "iam:DeleteVirtualMFADevice",
          "iam:EnableMFADevice",
          "iam:ListMFADevices",
          "iam:ResyncMFADevice",
          "iam:DeactivateMFADevice"
        ]
        Resource = [
          "arn:aws:iam::*:mfa/$${aws:username}",
          "arn:aws:iam::*:user/$${aws:username}"
        ]
      }
    ]
  })
}

# Attach self-manage policy to group
resource "aws_iam_group_policy_attachment" "self_manage" {
  group      = aws_iam_group.trainees.name
  policy_arn = aws_iam_policy.self_manage.arn
}

# Enforce MFA policy - deny all actions unless MFA is present
resource "aws_iam_policy" "enforce_mfa" {
  name        = "${local.prefix}-EnforceMFA"
  description = "Deny all actions except MFA setup unless MFA is present"

  tags = local.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowViewAccountInfo"
        Effect = "Allow"
        Action = [
          "iam:GetAccountPasswordPolicy",
          "iam:ListVirtualMFADevices"
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowManageOwnMFAWithoutMFA"
        Effect = "Allow"
        Action = [
          "iam:CreateVirtualMFADevice",
          "iam:EnableMFADevice",
          "iam:ListMFADevices",
          "iam:ResyncMFADevice"
        ]
        Resource = [
          "arn:aws:iam::*:mfa/$${aws:username}",
          "arn:aws:iam::*:user/$${aws:username}"
        ]
      },
      {
        Sid    = "AllowChangePasswordWithoutMFA"
        Effect = "Allow"
        Action = [
          "iam:ChangePassword",
          "iam:GetUser"
        ]
        Resource = "arn:aws:iam::*:user/$${aws:username}"
      },
      {
        Sid    = "DenyAllExceptMFASetupWithoutMFA"
        Effect = "Deny"
        NotAction = [
          "iam:CreateVirtualMFADevice",
          "iam:EnableMFADevice",
          "iam:GetUser",
          "iam:ListMFADevices",
          "iam:ListVirtualMFADevices",
          "iam:ResyncMFADevice",
          "iam:ChangePassword",
          "iam:GetAccountPasswordPolicy",
          "sts:GetSessionToken"
        ]
        Resource = "*"
        Condition = {
          BoolIfExists = {
            "aws:MultiFactorAuthPresent" = "false"
          }
        }
      }
    ]
  })
}

# Attach MFA enforcement policy to group
resource "aws_iam_group_policy_attachment" "enforce_mfa" {
  group      = aws_iam_group.trainees.name
  policy_arn = aws_iam_policy.enforce_mfa.arn
}

# Deny users from modifying the group
resource "aws_iam_policy" "deny_group_modification" {
  name        = "${local.prefix}-DenyGroupModification"
  description = "Deny trainees from modifying the trainee group or its policies"

  tags = local.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DenyGroupModification"
        Effect = "Deny"
        Action = [
          "iam:AddUserToGroup",
          "iam:RemoveUserFromGroup",
          "iam:DeleteGroup",
          "iam:UpdateGroup",
          "iam:AttachGroupPolicy",
          "iam:DetachGroupPolicy",
          "iam:PutGroupPolicy",
          "iam:DeleteGroupPolicy"
        ]
        Resource = aws_iam_group.trainees.arn
      }
    ]
  })
}

# Attach deny group modification policy to group
resource "aws_iam_group_policy_attachment" "deny_group_modification" {
  group      = aws_iam_group.trainees.name
  policy_arn = aws_iam_policy.deny_group_modification.arn
}
