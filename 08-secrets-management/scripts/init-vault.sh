#!/usr/bin/env bash
# =============================================================
# init-vault.sh - Initialize Vault with all secrets engines
# =============================================================
# This script configures Vault after startup:
#   1. Writes policies
#   2. Enables AppRole auth
#   3. Enables database secrets engine (dynamic Postgres creds)
#   4. Enables Transit secrets engine (encryption as a service)
#   5. Enables PKI secrets engine (Vault as a CA)
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-root-token}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"

header() { echo ""; echo "=== $1 ==="; }

# Helper: Vault API call
vault_api() {
    local method="$1" path="$2" data="${3:-}"
    if [ -n "$data" ]; then
        curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
            --request "$method" \
            --data "$data" \
            "$VAULT_ADDR/v1/$path" 2>/dev/null || true
    else
        curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
            --request "$method" \
            "$VAULT_ADDR/v1/$path" 2>/dev/null || true
    fi
}

# -----------------------------------------------------------
header "1. Writing Vault policies"
# -----------------------------------------------------------
for policy_file in "$LAB_DIR"/configs/vault-policies/*.hcl; do
    policy_name=$(basename "$policy_file" .hcl)
    echo "  Writing policy: $policy_name"
    POLICY_CONTENT=$(cat "$policy_file")
    vault_api PUT "sys/policies/acl/$policy_name" \
        "{\"policy\": $(echo "$POLICY_CONTENT" | jq -Rs .)}"
done

# -----------------------------------------------------------
header "2. Enabling AppRole auth method"
# -----------------------------------------------------------
vault_api POST "sys/auth/approle" '{"type": "approle"}'
echo "  AppRole auth method enabled"

# Create an AppRole tied to the app-policy
vault_api POST "auth/approle/role/my-app" '{
    "token_policies": ["app-policy"],
    "token_ttl": "1h",
    "token_max_ttl": "4h",
    "secret_id_ttl": "24h"
}'
echo "  Created AppRole role: my-app"

# Retrieve role_id and generate secret_id
ROLE_ID=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
    "$VAULT_ADDR/v1/auth/approle/role/my-app/role-id" | jq -r .data.role_id)
SECRET_ID=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
    --request POST \
    "$VAULT_ADDR/v1/auth/approle/role/my-app/secret-id" | jq -r .data.secret_id)
echo "  Role ID:   $ROLE_ID"
echo "  Secret ID: $SECRET_ID"

# Write credentials to the app container
docker exec vault-sample-app sh -c "echo '$ROLE_ID' > /tmp/role_id" 2>/dev/null || true
docker exec vault-sample-app sh -c "echo '$SECRET_ID' > /tmp/secret_id" 2>/dev/null || true
echo "  Wrote AppRole credentials to app container"

# -----------------------------------------------------------
header "3. Enabling Database secrets engine (PostgreSQL)"
# -----------------------------------------------------------
bash "$SCRIPT_DIR/setup-db-engine.sh"

# -----------------------------------------------------------
header "4. Enabling Transit secrets engine"
# -----------------------------------------------------------
bash "$SCRIPT_DIR/setup-transit.sh"

# -----------------------------------------------------------
header "5. Enabling PKI secrets engine"
# -----------------------------------------------------------
bash "$SCRIPT_DIR/setup-pki.sh"

# -----------------------------------------------------------
header "6. Storing sample KV secrets"
# -----------------------------------------------------------
vault_api POST "secret/data/myapp/config" '{
    "data": {
        "api_key": "demo-api-key-12345",
        "feature_flags": "enable_new_ui=true",
        "log_level": "info"
    }
}'
echo "  Stored sample secrets at secret/myapp/config"

echo ""
echo "================================================"
echo "Vault initialization complete!"
echo "  - Policies: app-policy, admin-policy, readonly-policy"
echo "  - Auth: AppRole (role: my-app)"
echo "  - Engines: database, transit, pki, kv-v2"
echo "================================================"
