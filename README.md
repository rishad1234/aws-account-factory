# AWS Account Factory

Create IAM users for training with security policies.

## Prerequisites

- AWS CLI v2
- Terraform >= 1.0.0
- jq
- Access to AWS Management Account

Install with mise:
```bash
mise install
```

## Setup

1. **Configure AWS credentials** for the management account:
   ```bash
   aws sso login
   ```
   Or simply configure with access keys.

2. **Create `.env` file** with trainee names (one per line):
   ```bash
   cp .env.example .env
   # Edit .env with actual names
   ```

## Deploy

```bash
# Initialize Terraform
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole init

# Preview changes
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole plan

# Apply changes
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole apply
```

## Get Credentials

After deployment, get user passwords:
```bash
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole passwords
```

Or manually:
```bash
cd terraform && terraform output -json user_passwords | jq -r 'to_entries[] | "\(.key): \(.value)"'
```

Console URL: `https://123456789012.signin.aws.amazon.com/console`

## Reset Credentials

```bash
# Reset passwords only
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole reset-passwords

# Reset MFA only
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole reset-mfa

# Reset both passwords and MFA
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole reset-all
```

## User Onboarding

1. Login with temporary password
2. Reset password (required)
3. Set up MFA (required before accessing any services)
4. Re-login with MFA

## Policies Applied

| Policy | Purpose |
|--------|---------|
| AdministratorAccess | Full AWS access including IAM |
| DenyExpensiveServices | Block SageMaker, Bedrock, RDS, EKS, etc. |
| DenyExpensiveEC2 | Only t2.*, t3.*, t3a.* instances allowed |
| DenyPrivilegeEscalation | Cannot create users, modify group, or escalate privileges |
| EnforceMFA | Must set up MFA to use any service |
| SelfManage | Manage own password, MFA, access keys |

## What Trainees Can Do

- Create IAM roles and policies for services (Lambda, EC2, etc.)
- Use all AWS services (minus blocked expensive ones)
- Full hands-on learning experience

## What Trainees Cannot Do

- Create new IAM users
- Modify any trainee user (policies, groups, access keys, login profiles)
- Modify the trainee group or its policies
- Access billing, account settings, or Organizations
- Use expensive services (SageMaker, Bedrock, RDS, EKS, etc.)
- Launch large EC2 instances (only t2/t3/t3a allowed)

## Cleanup

```bash
./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole destroy
```
