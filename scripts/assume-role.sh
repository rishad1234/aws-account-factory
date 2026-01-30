#!/bin/bash

# ============================================
# AWS Account Factory - Role Assumption Script
# ============================================
#
# This script assumes a role in a target account
# and runs Terraform commands with those credentials.
#
# Usage:
#   ./scripts/assume-role.sh <account-id> <role-name> [command]
#
# Examples:
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole init
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole plan
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole apply
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole destroy
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole whoami
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole passwords
#   ./scripts/assume-role.sh 123456789012 OrganizationAccountAccessRole reset-passwords
#
# Commands:
#   init             - Initialize Terraform
#   plan             - Preview changes
#   apply            - Apply changes
#   destroy          - Destroy resources
#   whoami           - Show current identity
#   passwords        - Show user passwords
#   reset-passwords  - Reset all user passwords
#
# ============================================

set -e

# Parse arguments
if [ $# -lt 2 ]; then
    echo ""
    echo "AWS Account Factory - Role Assumption Script"
    echo ""
    echo "Usage: $0 <account-id> <role-name> [command]"
    echo ""
    echo "Arguments:"
    echo "  account-id    Target AWS account ID (e.g., 123456789012)"
    echo "  role-name     IAM role name to assume (e.g., OrganizationAccountAccessRole)"
    echo ""
    echo "Commands:"
    echo "  init             Initialize Terraform"
    echo "  plan             Preview Terraform changes"
    echo "  apply            Apply Terraform changes"
    echo "  destroy          Destroy all resources"
    echo "  whoami           Show current AWS identity"
    echo "  passwords        Show user passwords"
    echo "  reset-passwords  Reset all user passwords"
    echo ""
    echo "Examples:"
    echo "  $0 123456789012 OrganizationAccountAccessRole plan"
    echo "  $0 123456789012 OrganizationAccountAccessRole whoami"
    echo ""
    exit 1
fi

# Configuration from arguments
TARGET_ACCOUNT_ID="$1"
ROLE_NAME="$2"
COMMAND="${3:-shell}"

ROLE_ARN="arn:aws:iam::${TARGET_ACCOUNT_ID}:role/${ROLE_NAME}"
SESSION_NAME="terraform-session-$(date +%s)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
TERRAFORM_DIR="${PROJECT_DIR}/terraform"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if AWS CLI is installed
check_prerequisites() {
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed. Please install it first."
        exit 1
    fi

    if ! command -v terraform &> /dev/null; then
        log_error "Terraform is not installed. Please install it first."
        exit 1
    fi

    if ! command -v jq &> /dev/null; then
        log_error "jq is not installed. Please install it: brew install jq"
        exit 1
    fi
}

# Assume role and export credentials
assume_role() {
    log_info "Assuming role '${ROLE_NAME}' in account (${TARGET_ACCOUNT_ID})..."
    
    # Get temporary credentials
    CREDENTIALS=$(aws sts assume-role \
        --role-arn "${ROLE_ARN}" \
        --role-session-name "${SESSION_NAME}" \
        --duration-seconds 3600 \
        --output json 2>&1)
    
    if [ $? -ne 0 ]; then
        log_error "Failed to assume role. Error:"
        echo "$CREDENTIALS"
        exit 1
    fi

    # Export credentials
    export AWS_ACCESS_KEY_ID=$(echo "$CREDENTIALS" | jq -r '.Credentials.AccessKeyId')
    export AWS_SECRET_ACCESS_KEY=$(echo "$CREDENTIALS" | jq -r '.Credentials.SecretAccessKey')
    export AWS_SESSION_TOKEN=$(echo "$CREDENTIALS" | jq -r '.Credentials.SessionToken')
    
    log_info "Successfully assumed role. Credentials valid for 1 hour."
    
    # Verify we're in the right account
    CURRENT_ACCOUNT=$(aws sts get-caller-identity --query 'Account' --output text)
    if [ "$CURRENT_ACCOUNT" != "$TARGET_ACCOUNT_ID" ]; then
        log_error "Failed to switch to target account. Current account: $CURRENT_ACCOUNT"
        exit 1
    fi
    
    log_info "Verified: Now operating in account ${CURRENT_ACCOUNT}"
}

# Run Terraform command
run_terraform() {
    local cmd=$1
    
    if [ ! -d "$TERRAFORM_DIR" ]; then
        log_error "Terraform directory not found: $TERRAFORM_DIR"
        exit 1
    fi
    
    # Generate tfvars from .env before running terraform
    log_info "Generating terraform.tfvars from .env..."
    "${SCRIPT_DIR}/generate-tfvars.sh"
    
    cd "$TERRAFORM_DIR"
    
    case $cmd in
        init)
            log_info "Initializing Terraform..."
            terraform init
            ;;
        plan)
            log_info "Running Terraform plan..."
            terraform plan
            ;;
        apply)
            log_info "Applying Terraform changes..."
            terraform apply
            ;;
        destroy)
            log_warn "This will destroy all resources!"
            terraform destroy
            ;;
        *)
            log_error "Unknown Terraform command: $cmd"
            exit 1
            ;;
    esac
}

show_passwords() {
    cd "$TERRAFORM_DIR"
    log_info "User passwords:"
    echo ""
    terraform output -json user_passwords | jq -r 'to_entries[] | "\(.key): \(.value)"'
    echo ""
    log_info "Console URL: https://${TARGET_ACCOUNT_ID}.signin.aws.amazon.com/console"
}

reset_passwords() {
    cd "$TERRAFORM_DIR"
    log_warn "This will reset ALL user passwords!"
    echo ""
    read -p "Are you sure? (yes/no): " confirm
    if [ "$confirm" != "yes" ]; then
        log_info "Aborted."
        exit 0
    fi
    
    log_info "Tainting password resources..."
    
    for user in $(terraform output -json created_users | jq -r '.[]'); do
        terraform taint "random_password.user_passwords[\"$user\"]" 2>/dev/null || true
        terraform taint "aws_iam_user_login_profile.users[\"$user\"]" 2>/dev/null || true
    done
    
    log_info "Applying new passwords..."
    terraform apply -auto-approve
    
    log_info "Passwords reset successfully!"
    echo ""
    show_passwords
}

reset_mfa() {
    log_info "Resetting MFA for all users..."
    
    for user in $(cd "$TERRAFORM_DIR" && terraform output -json created_users | jq -r '.[]'); do
        log_info "Resetting MFA for $user..."
        
        # List and deactivate MFA devices
        mfa_devices=$(aws iam list-mfa-devices --user-name "$user" --query 'MFADevices[*].SerialNumber' --output text 2>/dev/null || true)
        
        for mfa in $mfa_devices; do
            if [ -n "$mfa" ]; then
                log_info "  Deactivating MFA: $mfa"
                aws iam deactivate-mfa-device --user-name "$user" --serial-number "$mfa" 2>/dev/null || true
                
                # Delete virtual MFA device if it exists
                aws iam delete-virtual-mfa-device --serial-number "$mfa" 2>/dev/null || true
            fi
        done
    done
    
    log_info "MFA reset complete!"
}

reset_all() {
    log_warn "This will reset ALL user passwords AND MFA devices!"
    echo ""
    read -p "Are you sure? (yes/no): " confirm
    if [ "$confirm" != "yes" ]; then
        log_info "Aborted."
        exit 0
    fi
    
    # Reset MFA first
    reset_mfa
    
    # Then reset passwords
    cd "$TERRAFORM_DIR"
    log_info "Tainting password resources..."
    
    for user in $(terraform output -json created_users | jq -r '.[]'); do
        terraform taint "random_password.user_passwords[\"$user\"]" 2>/dev/null || true
        terraform taint "aws_iam_user_login_profile.users[\"$user\"]" 2>/dev/null || true
    done
    
    log_info "Applying new passwords..."
    terraform apply -auto-approve
    
    log_info "All credentials reset successfully!"
    echo ""
    show_passwords
}

main() {
    check_prerequisites
    
    case $COMMAND in
        init|plan|apply|destroy)
            assume_role
            run_terraform "$COMMAND"
            ;;
        whoami)
            assume_role
            aws sts get-caller-identity
            ;;
        passwords)
            show_passwords
            ;;
        reset-passwords)
            assume_role
            reset_passwords
            ;;
        reset-mfa)
            assume_role
            reset_mfa
            ;;
        reset-all)
            assume_role
            reset_all
            ;;
        *)
            log_error "Unknown command: $COMMAND"
            echo ""
            echo "Valid commands: init, plan, apply, destroy, whoami, passwords, reset-passwords, reset-mfa, reset-all"
            exit 1
            ;;
    esac
}

main "$@"
