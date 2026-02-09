#!/usr/bin/env bash
# Drill 2: Break-Glass Emergency Access
# A critical service is down and normal access is unavailable
set -euo pipefail

API_URL="http://localhost:8081"
STATE_DIR="$(dirname "$0")/../.drill-state/drill-2"
mkdir -p "$STATE_DIR"

echo "============================================"
echo " DRILL 2: Break-Glass Emergency Access"
echo "============================================"
echo ""
echo "SCENARIO: The API service is experiencing issues."
echo "Normal authentication is partially broken. You need"
echo "to use break-glass emergency access to diagnose"
echo "and verify the system."
echo ""
echo "YOUR OBJECTIVES:"
echo "  1. Activate break-glass: make break-glass-activate"
echo "  2. Use emergency credentials to verify system health"
echo "  3. Check Vault audit log for all break-glass actions"
echo "  4. Deactivate break-glass: make break-glass-deactivate"
echo "  5. Verify audit trail is complete"
echo ""

START_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$START_TIME" > "$STATE_DIR/start-time"

echo "[!] DRILL STARTS NOW. Timer is running."
echo "    Start time: $START_TIME"
echo ""

# Simulate partial outage: generate some errors
echo "[*] Simulating service degradation..."
(
  for i in $(seq 1 10); do
    curl -sf "$API_URL/api/nonexistent-endpoint" >/dev/null 2>&1 || true
    curl -sf "$API_URL/auth/login" -d '{"username":"bad","password":"bad"}' >/dev/null 2>&1 || true
    sleep 3
  done
) &
DEGRADATION_PID=$!

echo "Steps:"
echo "  1. Run: make break-glass-activate"
echo "  2. Use the emergency creds to access the system"
echo "  3. Check Vault audit: docker exec ir-vault cat /vault/logs/audit.log 2>/dev/null | tail -5"
echo "  4. Run: make break-glass-deactivate"
echo ""
echo "Press ENTER when you have activated break-glass..."
read -r
DETECT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$DETECT_TIME" > "$STATE_DIR/detect-time"

echo "Press ENTER when you have completed diagnosis and deactivated break-glass..."
read -r
CONTAIN_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$CONTAIN_TIME" > "$STATE_DIR/contain-time"

kill $DEGRADATION_PID 2>/dev/null || true

echo ""
echo "============================================"
echo " DRILL 2 COMPLETE"
echo "============================================"

START_EPOCH=$(date -d "$START_TIME" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$START_TIME" +%s 2>/dev/null || echo 0)
CONTAIN_EPOCH=$(date -d "$CONTAIN_TIME" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$CONTAIN_TIME" +%s 2>/dev/null || echo 0)

if [ "$START_EPOCH" -gt 0 ] && [ "$CONTAIN_EPOCH" -gt 0 ]; then
  TOTAL=$((CONTAIN_EPOCH - START_EPOCH))
  echo "  Total drill time: ${TOTAL}s"
fi

echo ""
echo "Key checks:"
echo "  - Was break-glass token revoked? (should be after deactivate)"
echo "  - Is Vault audit log showing all actions?"
echo "  - Did you use the minimum access needed?"
echo ""
echo "Next: make drill-score"
