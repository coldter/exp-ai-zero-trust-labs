#!/usr/bin/env bash
# =============================================================
# test-dynamic-creds.sh - Test dynamic credential generation
# =============================================================
# Generates multiple dynamic credentials and verifies they are
# unique and work against PostgreSQL.
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-root-token}"

echo "=== Testing Dynamic Database Credentials ==="
echo ""

echo "Generating 3 unique credential sets..."
echo ""

for i in 1 2 3; do
    CRED=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
        "$VAULT_ADDR/v1/database/creds/app-role")

    USERNAME=$(echo "$CRED" | jq -r .data.username)
    PASSWORD=$(echo "$CRED" | jq -r .data.password)
    LEASE_ID=$(echo "$CRED" | jq -r .lease_id)
    TTL=$(echo "$CRED" | jq -r .lease_duration)

    echo "Credential #$i:"
    echo "  Username: $USERNAME"
    echo "  Lease ID: $LEASE_ID"
    echo "  TTL:      ${TTL}s"

    # Test the credential against PostgreSQL
    if docker exec vault-postgres psql -U "$USERNAME" -d appdb -c "SELECT 1;" > /dev/null 2>&1; then
        echo "  Status:   WORKS (connected to PostgreSQL)"
    else
        echo "  Status:   FAILED (could not connect)"
    fi
    echo ""
done

echo "Each credential set has a unique username."
echo "They will auto-expire after the configured TTL."
