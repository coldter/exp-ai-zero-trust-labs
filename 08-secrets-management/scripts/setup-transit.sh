#!/usr/bin/env bash
# =============================================================
# setup-transit.sh - Configure Vault Transit Secrets Engine
# =============================================================
# Transit provides encryption as a service. Applications send
# plaintext to Vault and get back ciphertext. The encryption key
# never leaves Vault -- apps never see it.
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-root-token}"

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

# Enable the Transit secrets engine
echo "  Enabling Transit secrets engine..."
vault_api POST "sys/mounts/transit" '{"type": "transit"}'

# Create an encryption key for the application
# - type: aes256-gcm96 (AES-256 with GCM, 96-bit nonce)
# - This key is used for encrypt/decrypt operations
# - The key material never leaves Vault
echo "  Creating encryption key: my-app-key..."
vault_api POST "transit/keys/my-app-key" '{"type": "aes256-gcm96"}'

# Enable key rotation (allows rotating without re-encrypting data)
# After rotation, old ciphertext still decrypts (Vault keeps old versions)
echo "  Configuring key for rotation..."
vault_api POST "transit/keys/my-app-key/config" '{
    "min_decryption_version": 1,
    "min_encryption_version": 0,
    "deletion_allowed": false
}'

echo "  Transit secrets engine configured successfully"
echo "  Key: my-app-key (aes256-gcm96)"
