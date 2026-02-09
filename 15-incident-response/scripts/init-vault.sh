#!/usr/bin/env bash
# Initialize Vault with break-glass emergency credentials
set -euo pipefail

VAULT_ADDR="http://localhost:8200"
VAULT_TOKEN="ir-root-token"

echo "[*] Configuring Vault break-glass credentials..."

# Enable KV v2 secrets engine for break-glass
curl -sf -X POST \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/sys/mounts/break-glass" \
  -d '{"type":"kv","options":{"version":"2"}}' >/dev/null 2>&1 || true

# Store break-glass emergency credentials
curl -sf -X POST \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/break-glass/data/emergency-admin" \
  -d '{
    "data": {
      "username": "emergency-admin",
      "password": "break-glass-emergency-2024",
      "scope": "full-admin",
      "max_ttl": "300",
      "note": "USE ONLY IN EMERGENCIES. All access is audited."
    }
  }' >/dev/null

# Store database emergency credentials
curl -sf -X POST \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/break-glass/data/emergency-db" \
  -d '{
    "data": {
      "host": "database",
      "port": "5432",
      "username": "app",
      "password": "app-secret",
      "database": "production",
      "note": "Emergency DB access. All queries will be logged."
    }
  }' >/dev/null

# Create break-glass policy (read-only access to emergency creds)
curl -sf -X PUT \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/sys/policies/acl/break-glass-policy" \
  -d '{
    "policy": "path \"break-glass/data/*\" {\n  capabilities = [\"read\"]\n}\npath \"sys/audit\" {\n  capabilities = [\"read\", \"sudo\"]\n}\npath \"sys/audit/*\" {\n  capabilities = [\"create\", \"read\", \"update\", \"sudo\"]\n}"
  }' >/dev/null

# Create a break-glass token with short TTL
BREAK_GLASS_TOKEN=$(curl -sf -X POST \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/auth/token/create" \
  -d '{
    "policies": ["break-glass-policy"],
    "ttl": "5m",
    "renewable": false,
    "display_name": "break-glass-token",
    "num_uses": 10,
    "meta": {"purpose": "emergency-access", "created_by": "init-script"}
  }' | jq -r '.auth.client_token')

# Store the break-glass token for the drill
mkdir -p "$(dirname "$0")/../.drill-state"
echo "$BREAK_GLASS_TOKEN" > "$(dirname "$0")/../.drill-state/break-glass-token"

# Enable audit logging
curl -sf -X PUT \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/sys/audit/file" \
  -d '{"type":"file","options":{"file_path":"/vault/logs/audit.log"}}' >/dev/null 2>&1 || true

echo "[+] Vault break-glass credentials configured"
echo "    Break-glass token (5min TTL, 10 uses): stored in .drill-state/"
echo "    Emergency creds at: break-glass/data/emergency-admin"
echo "    Emergency DB creds at: break-glass/data/emergency-db"
