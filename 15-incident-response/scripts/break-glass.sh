#!/usr/bin/env bash
# Break-glass emergency access activation/deactivation
set -euo pipefail

VAULT_ADDR="http://localhost:8200"
STATE_DIR="$(dirname "$0")/../.drill-state"
ACTION="${1:-help}"

case "$ACTION" in
  activate)
    echo "============================================"
    echo " BREAK-GLASS: ACTIVATING EMERGENCY ACCESS"
    echo " All actions will be heavily audited"
    echo "============================================"
    echo ""

    BREAK_GLASS_TOKEN=$(cat "$STATE_DIR/break-glass-token" 2>/dev/null || echo "")
    if [ -z "$BREAK_GLASS_TOKEN" ]; then
      echo "[!] No break-glass token found. Run: make up (to reinitialize)"
      exit 1
    fi

    # Record activation time
    date -u +%Y-%m-%dT%H:%M:%SZ > "$STATE_DIR/break-glass-activated"

    # Retrieve emergency credentials
    echo "[*] Retrieving emergency admin credentials..."
    EMERGENCY_CREDS=$(curl -sf \
      -H "X-Vault-Token: $BREAK_GLASS_TOKEN" \
      "$VAULT_ADDR/v1/break-glass/data/emergency-admin" 2>/dev/null)

    if [ $? -eq 0 ] && [ -n "$EMERGENCY_CREDS" ]; then
      echo "[+] Emergency credentials retrieved:"
      echo "$EMERGENCY_CREDS" | jq '.data.data | {username, scope, note}'
      echo ""
      echo "[*] Retrieving emergency DB credentials..."
      DB_CREDS=$(curl -sf \
        -H "X-Vault-Token: $BREAK_GLASS_TOKEN" \
        "$VAULT_ADDR/v1/break-glass/data/emergency-db")
      echo "$DB_CREDS" | jq '.data.data | {host, port, database, note}'
      echo ""
      echo "[!] REMINDER: Break-glass token has 5-minute TTL and 10 uses max."
      echo "[!] Enhanced audit logging is active."
      echo "[!] Run 'make break-glass-deactivate' when done."
    else
      echo "[!] Failed to retrieve credentials. Token may be expired."
      echo "[!] Re-run 'make up' to reinitialize."
      exit 1
    fi
    ;;

  deactivate)
    echo "============================================"
    echo " BREAK-GLASS: DEACTIVATING EMERGENCY ACCESS"
    echo "============================================"
    echo ""

    if [ -f "$STATE_DIR/break-glass-activated" ]; then
      ACTIVATED=$(cat "$STATE_DIR/break-glass-activated")
      DEACTIVATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)
      echo "[*] Break-glass was activated at: $ACTIVATED"
      echo "[*] Deactivating at: $DEACTIVATED"

      # Revoke the break-glass token
      BREAK_GLASS_TOKEN=$(cat "$STATE_DIR/break-glass-token" 2>/dev/null || echo "")
      if [ -n "$BREAK_GLASS_TOKEN" ]; then
        curl -sf -X POST \
          -H "X-Vault-Token: ir-root-token" \
          "$VAULT_ADDR/v1/auth/token/revoke" \
          -d "{\"token\":\"$BREAK_GLASS_TOKEN\"}" >/dev/null 2>&1 || true
        echo "[+] Break-glass token revoked"
      fi

      rm -f "$STATE_DIR/break-glass-activated"
      echo "[+] Break-glass deactivated"
      echo ""
      echo "[*] Review the Vault audit log for all break-glass actions:"
      echo "    docker exec ir-vault cat /vault/logs/audit.log | tail -20"
    else
      echo "[*] Break-glass was not active."
    fi
    ;;

  *)
    echo "Usage: $0 {activate|deactivate}"
    echo ""
    echo "  activate    - Retrieve emergency credentials from Vault"
    echo "  deactivate  - Revoke break-glass token, end emergency access"
    ;;
esac
