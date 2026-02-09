#!/usr/bin/env bash
# Drill 1: Compromised Service Account
# A service account starts making unusual API calls
set -euo pipefail

AUTH_URL="http://localhost:8080"
API_URL="http://localhost:8081"
STATE_DIR="$(dirname "$0")/../.drill-state/drill-1"
mkdir -p "$STATE_DIR"

echo "============================================"
echo " DRILL 1: Compromised Service Account"
echo "============================================"
echo ""
echo "SCENARIO: The 'svc-backup' service account has been"
echo "compromised. An attacker is using its credentials to"
echo "enumerate endpoints and access sensitive data."
echo ""
echo "YOUR OBJECTIVES:"
echo "  1. Detect the anomalous behavior (check Grafana or logs)"
echo "  2. Identify which account is compromised"
echo "  3. Contain: revoke the compromised account's sessions"
echo "  4. Verify containment"
echo ""
echo "TOOLS:"
echo "  - Grafana:     http://localhost:3000"
echo "  - Logs:        make logs"
echo "  - Containment: ./scripts/contain.sh revoke-user <username>"
echo "  - Sessions:    ./scripts/contain.sh show-sessions"
echo ""

# Record drill start time
START_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$START_TIME" > "$STATE_DIR/start-time"

echo "[!] DRILL STARTS NOW. Timer is running."
echo "    Start time: $START_TIME"
echo ""
echo "Press ENTER when you've detected the anomaly..."
echo "(The attack is running in the background)"
echo ""

# Start the simulated attack in the background
(
  # Attacker logs in as the compromised service account
  SVC_TOKEN=$(curl -sf "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"svc-backup","password":"backup-svc-key"}' | jq -r '.token')

  # Simulate attacker behavior: rapid endpoint enumeration
  for i in $(seq 1 30); do
    # Hit various endpoints rapidly (anomalous for a backup service)
    curl -sf -H "Authorization: Bearer $SVC_TOKEN" "$API_URL/api/users" >/dev/null 2>&1
    curl -sf -H "Authorization: Bearer $SVC_TOKEN" "$API_URL/api/orders" >/dev/null 2>&1
    curl -sf -H "Authorization: Bearer $SVC_TOKEN" "$API_URL/api/secrets" >/dev/null 2>&1
    curl -sf -H "Authorization: Bearer $SVC_TOKEN" "$API_URL/api/admin/config" >/dev/null 2>&1
    curl -sf -H "Authorization: Bearer $SVC_TOKEN" "$API_URL/api/bulk-export" >/dev/null 2>&1
    sleep 2
  done
) &
ATTACK_PID=$!

# Wait for user to detect
read -r
DETECT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$DETECT_TIME" > "$STATE_DIR/detect-time"
echo "[*] Detection recorded at: $DETECT_TIME"
echo ""
echo "Now contain the incident!"
echo "  Hint: ./scripts/contain.sh revoke-user svc-backup"
echo ""
echo "Press ENTER when containment is complete..."
read -r

CONTAIN_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$CONTAIN_TIME" > "$STATE_DIR/contain-time"

# Kill the attack if still running
kill $ATTACK_PID 2>/dev/null || true

echo ""
echo "============================================"
echo " DRILL 1 COMPLETE"
echo "============================================"

# Calculate times
START_EPOCH=$(date -d "$START_TIME" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$START_TIME" +%s 2>/dev/null || echo 0)
DETECT_EPOCH=$(date -d "$DETECT_TIME" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$DETECT_TIME" +%s 2>/dev/null || echo 0)
CONTAIN_EPOCH=$(date -d "$CONTAIN_TIME" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$CONTAIN_TIME" +%s 2>/dev/null || echo 0)

if [ "$START_EPOCH" -gt 0 ] && [ "$DETECT_EPOCH" -gt 0 ] && [ "$CONTAIN_EPOCH" -gt 0 ]; then
  MTTD=$((DETECT_EPOCH - START_EPOCH))
  MTTC=$((CONTAIN_EPOCH - DETECT_EPOCH))
  TOTAL=$((CONTAIN_EPOCH - START_EPOCH))
  echo "  MTTD (detect):  ${MTTD}s"
  echo "  MTTC (contain): ${MTTC}s"
  echo "  Total exposure: ${TOTAL}s"
fi

echo ""
echo "Next steps:"
echo "  1. Run: make reconstruct-timeline"
echo "  2. Run: make generate-postmortem"
echo "  3. Check your score: make drill-score"
