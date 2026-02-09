#!/usr/bin/env bash
# Drill 3: Data Exfiltration Detection
# An insider is bulk-querying sensitive data
set -euo pipefail

AUTH_URL="http://localhost:8080"
API_URL="http://localhost:8081"
STATE_DIR="$(dirname "$0")/../.drill-state/drill-3"
mkdir -p "$STATE_DIR"

echo "============================================"
echo " DRILL 3: Data Exfiltration Detection"
echo "============================================"
echo ""
echo "SCENARIO: A user account (charlie, a 'viewer') has"
echo "started making unusual bulk data queries. This looks"
echo "like data exfiltration by an insider or a compromised"
echo "account."
echo ""
echo "YOUR OBJECTIVES:"
echo "  1. Detect the exfiltration pattern in logs/Grafana"
echo "  2. Identify which account and what data is being accessed"
echo "  3. Contain: revoke the user's sessions"
echo "  4. Preserve evidence: export relevant log entries"
echo "  5. Measure: how much data was accessed before detection?"
echo ""
echo "TOOLS:"
echo "  - Grafana:     http://localhost:3000"
echo "  - Logs:        make logs"
echo "  - Timeline:    make reconstruct-timeline"
echo "  - Containment: ./scripts/contain.sh revoke-user charlie"
echo ""

START_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$START_TIME" > "$STATE_DIR/start-time"

echo "[!] DRILL STARTS NOW. Timer is running."
echo "    Start time: $START_TIME"
echo ""
echo "The exfiltration is happening in the background..."
echo ""

# Generate normal traffic in background
(
  ALICE_TOKEN=$(curl -sf "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"alice","password":"alice123"}' | jq -r '.token')
  for i in $(seq 1 15); do
    curl -sf -H "Authorization: Bearer $ALICE_TOKEN" "$API_URL/api/me" >/dev/null 2>&1
    sleep 5
  done
) &

# Simulate exfiltration by charlie
(
  CHARLIE_TOKEN=$(curl -sf "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"charlie","password":"charlie123"}' | jq -r '.token')

  ACCESS_COUNT=0
  for i in $(seq 1 25); do
    # Rapidly query all data endpoints
    curl -sf -H "Authorization: Bearer $CHARLIE_TOKEN" "$API_URL/api/users?limit=100" >/dev/null 2>&1
    ((ACCESS_COUNT++))
    curl -sf -H "Authorization: Bearer $CHARLIE_TOKEN" "$API_URL/api/orders?limit=100" >/dev/null 2>&1
    ((ACCESS_COUNT++))
    # Try to access secrets (should fail for viewer, but the attempt is logged)
    curl -sf -H "Authorization: Bearer $CHARLIE_TOKEN" "$API_URL/api/secrets" >/dev/null 2>&1
    ((ACCESS_COUNT++))
    # Try bulk export (should fail, but attempt is logged)
    curl -sf -H "Authorization: Bearer $CHARLIE_TOKEN" "$API_URL/api/bulk-export" >/dev/null 2>&1
    ((ACCESS_COUNT++))
    sleep 2
  done
  echo "$ACCESS_COUNT" > "$STATE_DIR/total-access-attempts"
) &
ATTACK_PID=$!

echo "Press ENTER when you've detected the exfiltration..."
read -r
DETECT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$DETECT_TIME" > "$STATE_DIR/detect-time"
echo "[*] Detection recorded at: $DETECT_TIME"
echo ""

echo "Now contain the exfiltration!"
echo "  Hint: ./scripts/contain.sh revoke-user charlie"
echo ""
echo "Press ENTER when containment is complete..."
read -r
CONTAIN_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "$CONTAIN_TIME" > "$STATE_DIR/contain-time"

kill $ATTACK_PID 2>/dev/null || true
wait 2>/dev/null || true

echo ""
echo "============================================"
echo " DRILL 3 COMPLETE"
echo "============================================"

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

TOTAL_ATTEMPTS=$(cat "$STATE_DIR/total-access-attempts" 2>/dev/null || echo "unknown")
echo "  Data access attempts during drill: $TOTAL_ATTEMPTS"
echo ""
echo "Next steps:"
echo "  1. Run: make reconstruct-timeline"
echo "  2. Run: make generate-postmortem"
echo "  3. Answer: How much data did charlie access before you stopped them?"
echo "  4. Check your score: make drill-score"
