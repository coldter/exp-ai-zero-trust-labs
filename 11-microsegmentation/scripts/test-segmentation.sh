#!/usr/bin/env bash
# =============================================================
# test-segmentation.sh - Verify network isolation is working
# =============================================================
# Tests that services can only reach their authorized peers.
# =============================================================

set -euo pipefail

echo "=== Testing Network Segmentation ==="
echo ""

PASS=0
FAIL=0

# Test connectivity from a specific container
test_reach() {
    local from="$1" to="$2" port="$3" expected="$4" desc="$5"
    local result

    if docker exec "$from" sh -c "nc -z -w 2 $to $port" 2>/dev/null; then
        result="reachable"
    else
        result="blocked"
    fi

    if [ "$result" = "$expected" ]; then
        echo "  PASS: $desc ($result)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $desc (expected: $expected, got: $result)"
        FAIL=$((FAIL + 1))
    fi
}

echo "--- Attacker Container ---"
test_reach "seg-attacker" "frontend"        80   "reachable" "attacker -> frontend"
test_reach "seg-attacker" "api-gateway"     8080 "blocked"   "attacker -> api-gateway"
test_reach "seg-attacker" "user-service"    8081 "blocked"   "attacker -> user-service"
test_reach "seg-attacker" "payment-service" 8082 "blocked"   "attacker -> payment-service"
test_reach "seg-attacker" "database"        5432 "blocked"   "attacker -> database"

echo ""
echo "--- Frontend ---"
test_reach "seg-frontend"    "api-gateway"     8080 "reachable" "frontend -> api-gateway"
test_reach "seg-frontend"    "database"        5432 "blocked"   "frontend -> database"
test_reach "seg-frontend"    "payment-service" 8082 "blocked"   "frontend -> payment-service"

echo ""
echo "--- API Gateway ---"
test_reach "seg-api-gateway" "user-service"    8081 "reachable" "api-gateway -> user-service"
test_reach "seg-api-gateway" "payment-service" 8082 "reachable" "api-gateway -> payment-service"
test_reach "seg-api-gateway" "database"        5432 "blocked"   "api-gateway -> database (must go via services)"

echo ""
echo "--- Backend Services ---"
test_reach "seg-user-service"    "database" 5432 "reachable" "user-service -> database"
test_reach "seg-payment-service" "database" 5432 "reachable" "payment-service -> database"
test_reach "seg-user-service"    "payment-service" 8082 "blocked" "user-service -> payment-service (isolated)"

echo ""
echo "==========================================="
echo "Results: $PASS passed, $FAIL failed"
echo "==========================================="

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
