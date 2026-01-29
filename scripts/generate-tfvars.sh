#!/bin/bash

# ============================================
# Generate terraform.tfvars from .env file
# ============================================
#
# Usage: ./scripts/generate-tfvars.sh
#
# ============================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="${PROJECT_DIR}/.env"
TFVARS_FILE="${PROJECT_DIR}/terraform/terraform.tfvars"

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if .env exists
if [ ! -f "$ENV_FILE" ]; then
    log_error ".env file not found at: $ENV_FILE"
    exit 1
fi

log_info "Reading names from: $ENV_FILE"

# Read names from .env (skip comments and empty lines)
NAMES=$(grep -v '^#' "$ENV_FILE" | grep -v '^$' | tr '\n' ',' | sed 's/,$//')

# Convert to Terraform list format with prefix
USERS_LIST=""
while IFS= read -r name || [[ -n "$name" ]]; do
    # Skip comments and empty lines
    [[ "$name" =~ ^#.*$ ]] && continue
    [[ -z "$name" ]] && continue
    
    # Convert to lowercase and add prefix
    name_lower=$(echo "$name" | tr '[:upper:]' '[:lower:]')
    USERS_LIST="${USERS_LIST}  \"trainee-2026-${name_lower}\",\n"
done < "$ENV_FILE"

# Remove trailing comma and newline
USERS_LIST=$(echo -e "$USERS_LIST" | sed '$ s/,$//')

# Generate tfvars file
cat > "$TFVARS_FILE" << EOF
# ============================================
# Auto-generated from .env file
# Generated on: $(date)
# ============================================

users = [
${USERS_LIST}
]

# AWS Region
aws_region = "us-east-1"

# Console login settings
create_login_profile    = true
create_access_keys      = false
password_reset_required = true

# Policy to attach (PowerUserAccess by default)
policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
EOF

log_info "Generated: $TFVARS_FILE"
log_info "Users to be created:"
echo -e "$USERS_LIST" | sed 's/^/  /'
