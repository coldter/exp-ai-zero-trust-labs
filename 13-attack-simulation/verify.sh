#!/usr/bin/env bash
# =============================================================================
# Lab 13 Verification Script
# =============================================================================
# Tests that the attack simulation environment is healthy and ready:
# 1. Auth server is running and accepts logins
# 2. API server is running and validates tokens
# 3. Database has sample data
# 4. Attacker container is ready
# 5. Attack scenarios are mounteded and executable

set -euo pipefail

PASS=0
FAIL=0
TOTAL=0

check() {
    local name="$1"
    local result="$2"
    TOTAL=$((TOTAL + 1))
    if [ "$result" -eq 0 ]; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name"
        FAIL=$((FAIL + 1))
    fi
}

echo "================================================"
echo "  Lab 13: Attack Simulation Verification"
echo "================================================"
echo ""

# --- Service Health ---
echo "Service Health:"

curl -sf http://localhost:8081/health > /dev/null 2>&1
check "Auth server is healthy" $?

curl -sf http://localhost:8082/health > /dev/null 2>&1
check "API server is healthy" $?

docker exec zt-database pg_isready -U appuser -d labdata > /dev/null 2>&1
check "Database is ready" $?

docker exec zt-attacker true > /dev/null 2>&1
check "Attacker container is running" $?

echo ""

# --- Auth Flow ---
echo "Authentication Flow:"

LOGIN_RESP=$(curl -sf -X POST http://localhost:8081/auth/login \
    -H "Content-Type: application/json" \
    -d '{"username":"alice","password":"alice-secure-pass-2024"}' 2>/dev/null || echo "")
TOKEN=$(echo "$LOGIN_RESP" | jq -r '.token // empty' 2>/dev/null)
[ -n "$TOKEN" ]
check "Can authenticate and receive token" $?

if [ -n "$TOKEN" ]; then
    VALIDATE=$(curl -sf http://localhost:8081/auth/validate \
        -H "Authorization: Bearer $TOKEN" 2>/dev/null | jq -r '.valid' 2>/dev/null || echo "false")
    [ "$VALIDATE" = "true" ]
    check "Token validation works" $?

    API_CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $TOKEN" \
        http://localhost:8082/api/data 2>/dev/null)
    [ "$API_CODE" = "200" ]
    check "API accepts valid token" $?

    NOAUTH_CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
        http://localhost:8082/api/data 2>/dev/null)
    [ "$NOAUTH_CODE" = "401" ]
    check "API rejects request without token" $?
fi

echo ""

# --- Database ---
echo "Database:"

DB_TABLES=$(docker exec zt-database psql -U appuser -d labdata -t -c "SELECT count(*) FROM information_schema.tables WHERE table_schema='public'" 2>/dev/null | tr -d ' ')
[ "${DB_TABLES:-0}" -ge 3 ] 2>/dev/null
check "Database has sample tables (>= 3)" $?

echo ""

# --- Attack Scenarios ---
echo "Attack Scenarios:"

docker exec zt-attacker test -f /attack/scenarios/scenario-1-token-theft.sh 2>/dev/null
check "Scenario 1 (token theft) is mounted" $?

docker exec zt-attacker test -f /attack/scenarios/scenario-2-lateral-movement.sh 2>/dev/null
check "Scenario 2 (lateral movement) is mounted" $?

docker exec zt-attacker test -f /attack/scenarios/scenario-3-credential-stuffing.sh 2>/dev/null
check "Scenario 3 (credential stuffing) is mounted" $?

echo ""

# --- Summary ---
echo "================================================"
echo "  Results: $PASS passed, $FAIL failed (of $TOTAL)"
echo "================================================"

if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "Some checks failed. Services may still be starting."
    echo "Wait a few seconds and run 'make test' again."
    exit 1
fi

echo ""
echo "Environment is ready for attack simulations."
echo ""
echo "Run the scenarios:"
echo "  make scenario-1-token-theft"
echo "  make scenario-2-lateral-movement"
echo "  make scenario-3-session-hijack"
