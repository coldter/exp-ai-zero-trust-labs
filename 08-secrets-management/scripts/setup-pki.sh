#!/usr/bin/env bash
# =============================================================
# setup-pki.sh - Configure Vault PKI Secrets Engine
# =============================================================
# Vault becomes an internal Certificate Authority (CA).
# Services can request short-lived TLS certificates on demand,
# eliminating the need for long-lived certs or manual renewal.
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

# Enable the PKI secrets engine
echo "  Enabling PKI secrets engine..."
vault_api POST "sys/mounts/pki" '{"type": "pki"}'

# Set the maximum TTL for the PKI engine (1 year for the root CA)
vault_api POST "sys/mounts/pki/tune" '{"max_lease_ttl": "8760h"}'

# Generate a root CA certificate
echo "  Generating root CA certificate..."
vault_api POST "pki/root/generate/internal" '{
    "common_name": "Lab 08 Internal CA",
    "ttl": "8760h",
    "issuer_name": "lab08-root"
}' > /dev/null

# Configure CA and CRL URLs
vault_api POST "pki/config/urls" "{
    \"issuing_certificates\": \"$VAULT_ADDR/v1/pki/ca\",
    \"crl_distribution_points\": \"$VAULT_ADDR/v1/pki/crl\"
}"

# Create a role that can issue certificates
# - allowed_domains: only *.internal domains
# - max_ttl: certificates live up to 24 hours (short-lived!)
echo "  Creating PKI role: internal-app..."
vault_api POST "pki/roles/internal-app" '{
    "allowed_domains": ["internal"],
    "allow_subdomains": true,
    "max_ttl": "24h",
    "key_type": "ec",
    "key_bits": 256
}'

echo "  PKI secrets engine configured successfully"
echo "  CA: Lab 08 Internal CA"
echo "  Role: internal-app (*.internal, max 24h, EC P-256)"
