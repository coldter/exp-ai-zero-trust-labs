#!/usr/bin/env bash
# =============================================================
# verify.sh - Automated verification for Lab 08
# =============================================================
# Checks that all Vault features are working correctly.
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-root-token}"

PASS=0
FAIL=0

check() {
    local desc="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        echo "  PASS: $desc"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $desc"
        FAIL=$((FAIL + 1))
    fi
}

echo "=== Lab 08 Verification: Dynamic Secrets with Vault ==="
echo ""

# ----------------------------------------------------------
echo "--- Vault Server ---"
check "Vault is running and healthy" \
    curl -sf "$VAULT_ADDR/v1/sys/health"

check "Vault is initialized" \
    bash -c "curl -sf '$VAULT_ADDR/v1/sys/health' | jq -e '.initialized == true'"

check "Vault is unsealed" \
    bash -c "curl -sf '$VAULT_ADDR/v1/sys/health' | jq -e '.sealed == false'"

# ----------------------------------------------------------
echo ""
echo "--- KV Secrets Engine ---"
check "Can write a KV secret" \
    curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
        --request POST \
        --data '{"data": {"test": "verify"}}' \
        "$VAULT_ADDR/v1/secret/data/verify-test"

check "Can read a KV secret" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/secret/data/verify-test' | jq -e '.data.data.test == \"verify\"'"

# ----------------------------------------------------------
echo ""
echo "--- Database Secrets Engine ---"
check "Database engine is mounted" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/sys/mounts' | jq -e '.data[\"database/\"]'"

check "Can generate dynamic DB credentials" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/database/creds/app-role' | jq -e '.data.username'"

# Verify the dynamic credentials work against Postgres
DB_CRED=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
    "$VAULT_ADDR/v1/database/creds/app-role" 2>/dev/null || echo "{}")
DB_USER=$(echo "$DB_CRED" | jq -r '.data.username // empty')
if [ -n "$DB_USER" ]; then
    check "Dynamic credentials work against PostgreSQL" \
        docker exec vault-postgres psql -U "$DB_USER" -d appdb -c "SELECT 1;"
else
    echo "  FAIL: Dynamic credentials work against PostgreSQL"
    FAIL=$((FAIL + 1))
fi

# ----------------------------------------------------------
echo ""
echo "--- Transit Secrets Engine ---"
check "Transit engine is mounted" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/sys/mounts' | jq -e '.data[\"transit/\"]'"

ENCRYPTED=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
    --request POST \
    --data "{\"plaintext\": \"$(echo -n 'test' | base64)\"}" \
    "$VAULT_ADDR/v1/transit/encrypt/my-app-key" 2>/dev/null | jq -r '.data.ciphertext // empty')

if [ -n "$ENCRYPTED" ]; then
    check "Transit can encrypt data" true
    check "Transit can decrypt data" \
        bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
            --request POST \
            --data '{\"ciphertext\": \"$ENCRYPTED\"}' \
            '$VAULT_ADDR/v1/transit/decrypt/my-app-key' | jq -e '.data.plaintext'"
else
    echo "  FAIL: Transit can encrypt data"
    echo "  FAIL: Transit can decrypt data"
    FAIL=$((FAIL + 2))
fi

# ----------------------------------------------------------
echo ""
echo "--- PKI Secrets Engine ---"
check "PKI engine is mounted" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/sys/mounts' | jq -e '.data[\"pki/\"]'"

check "Can issue a TLS certificate" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        --request POST \
        --data '{\"common_name\": \"test.internal\", \"ttl\": \"1h\"}' \
        '$VAULT_ADDR/v1/pki/issue/internal-app' | jq -e '.data.certificate'"

# ----------------------------------------------------------
echo ""
echo "--- AppRole Auth ---"
check "AppRole auth method is enabled" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/sys/auth' | jq -e '.data[\"approle/\"]'"

# ----------------------------------------------------------
echo ""
echo "--- Policies ---"
check "app-policy exists" \
    bash -c "curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/sys/policies/acl/app-policy' | jq -e '.data.policy'"

check "Policy enforcement works (denied access)" \
    bash -c "
    ROLE_ID=\$(curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        '$VAULT_ADDR/v1/auth/approle/role/my-app/role-id' | jq -r .data.role_id)
    SECRET_ID=\$(curl -sf --header 'X-Vault-Token: $VAULT_TOKEN' \
        --request POST \
        '$VAULT_ADDR/v1/auth/approle/role/my-app/secret-id' | jq -r .data.secret_id)
    APP_TOKEN=\$(curl -sf --request POST \
        --data \"{\\\"role_id\\\": \\\"\$ROLE_ID\\\", \\\"secret_id\\\": \\\"\$SECRET_ID\\\"}\" \
        '$VAULT_ADDR/v1/auth/approle/login' | jq -r .auth.client_token)
    # App should NOT be able to access admin paths
    HTTP_CODE=\$(curl -s -o /dev/null -w '%{http_code}' \
        --header \"X-Vault-Token: \$APP_TOKEN\" \
        '$VAULT_ADDR/v1/sys/policies/acl/admin-policy')
    [ \"\$HTTP_CODE\" = '403' ]
    "

# ----------------------------------------------------------
echo ""
echo "--- Sample Application ---"
check "Sample app is running" \
    curl -sf http://127.0.0.1:5000/health

# ----------------------------------------------------------
echo ""
echo "==========================================="
echo "Results: $PASS passed, $FAIL failed"
echo "==========================================="

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
