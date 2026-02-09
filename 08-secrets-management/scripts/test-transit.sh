#!/usr/bin/env bash
# =============================================================
# test-transit.sh - Test Transit encryption/decryption
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-root-token}"

echo "=== Testing Transit Secrets Engine ==="
echo ""

PLAINTEXT="sensitive-credit-card-4111-1111-1111-1111"
ENCODED=$(echo -n "$PLAINTEXT" | base64)

echo "Original:   $PLAINTEXT"
echo ""

# Encrypt
echo "Encrypting..."
CIPHERTEXT=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
    --request POST \
    --data "{\"plaintext\": \"$ENCODED\"}" \
    "$VAULT_ADDR/v1/transit/encrypt/my-app-key" | jq -r .data.ciphertext)
echo "Ciphertext: $CIPHERTEXT"
echo ""

# Decrypt
echo "Decrypting..."
DECRYPTED=$(curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
    --request POST \
    --data "{\"ciphertext\": \"$CIPHERTEXT\"}" \
    "$VAULT_ADDR/v1/transit/decrypt/my-app-key" | jq -r .data.plaintext | base64 -d)
echo "Decrypted:  $DECRYPTED"
echo ""

if [ "$PLAINTEXT" = "$DECRYPTED" ]; then
    echo "SUCCESS: Encryption round-trip verified!"
else
    echo "FAILURE: Decrypted text does not match original"
    exit 1
fi
