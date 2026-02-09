#!/usr/bin/env bash
# =============================================================
# verify.sh - Automated verification for Lab 09
# =============================================================

set -euo pipefail

OPA_URL="${OPA_URL:-http://127.0.0.1:8181}"
API_URL="${API_URL:-http://127.0.0.1:8080}"
BUNDLE_URL="${BUNDLE_URL:-http://127.0.0.1:8888}"

PASS=0
FAIL=0

check() {
    local desc="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        echo "  PASS: $desc"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $desc"
        FAIL=$((FAIL + 1))
    fi
}

opa_check() {
    local desc="$1" package="$2" input="$3" expected="$4"
    local result
    result=$(curl -sf -X POST "$OPA_URL/v1/data/$package/allow" \
        -d "{\"input\": $input}" 2>/dev/null | jq -r '.result // false')
    if [ "$result" = "$expected" ]; then
        echo "  PASS: $desc"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $desc (got: $result, expected: $expected)"
        FAIL=$((FAIL + 1))
    fi
}

echo "=== Lab 09 Verification: Policy-as-Code with OPA ==="
echo ""

# ----------------------------------------------------------
echo "--- Infrastructure ---"
check "OPA is running and healthy" \
    curl -sf "$OPA_URL/health"

check "Sample API is running" \
    curl -sf "$API_URL/health"

check "Bundle server is running" \
    curl -sf "$BUNDLE_URL/health"

# ----------------------------------------------------------
echo ""
echo "--- RBAC Policy ---"
opa_check "Admin can read" "authz" \
    '{"user":"alice","role":"admin","action":"read","resource":"docs"}' "true"

opa_check "Admin can delete" "authz" \
    '{"user":"alice","role":"admin","action":"delete","resource":"docs"}' "true"

opa_check "Developer can read" "authz" \
    '{"user":"bob","role":"developer","action":"read","resource":"docs"}' "true"

opa_check "Developer cannot delete" "authz" \
    '{"user":"bob","role":"developer","action":"delete","resource":"docs"}' "false"

opa_check "Viewer can read" "authz" \
    '{"user":"carol","role":"viewer","action":"read","resource":"docs"}' "true"

opa_check "Viewer cannot write" "authz" \
    '{"user":"carol","role":"viewer","action":"write","resource":"docs"}' "false"

opa_check "Unknown role denied" "authz" \
    '{"user":"eve","role":"hacker","action":"read","resource":"docs"}' "false"

opa_check "Unhealthy device denied" "authz" \
    '{"user":"alice","role":"admin","action":"read","resource":"docs","device_posture":"unhealthy"}' "false"

# ----------------------------------------------------------
echo ""
echo "--- ABAC Policy ---"
opa_check "Same dept + sufficient clearance allowed" "abac" \
    '{"user":"carol","department":"finance","clearance_level":"confidential","action":"read","resource":{"type":"report","department":"finance","sensitivity":"confidential"}}' "true"

opa_check "Cross-department denied" "abac" \
    '{"user":"dave","department":"engineering","clearance_level":"confidential","action":"read","resource":{"type":"report","department":"finance","sensitivity":"confidential"}}' "false"

opa_check "Public resource allowed for anyone" "abac" \
    '{"user":"anyone","department":"hr","clearance_level":"public","action":"read","resource":{"type":"page","department":"eng","sensitivity":"public"}}' "true"

# ----------------------------------------------------------
echo ""
echo "--- Network Policy ---"
opa_check "frontend -> api-gateway allowed" "network" \
    '{"source":"frontend","destination":"api-gateway","port":8080}' "true"

opa_check "frontend -> database denied" "network" \
    '{"source":"frontend","destination":"database","port":5432}' "false"

opa_check "api-gateway -> user-service allowed" "network" \
    '{"source":"api-gateway","destination":"user-service","port":8080}' "true"

# ----------------------------------------------------------
echo ""
echo "--- Sample API Integration ---"
check "API allows admin read" \
    bash -c "curl -sf '$API_URL/api/documents' -H 'X-User: alice' -H 'X-Role: admin' | jq -e '.documents'"

check "API denies viewer delete" \
    bash -c "HTTP_CODE=\$(curl -s -o /dev/null -w '%{http_code}' -X DELETE '$API_URL/api/documents' -H 'X-User: bob' -H 'X-Role: viewer'); [ \"\$HTTP_CODE\" = '403' ]"

# ----------------------------------------------------------
echo ""
echo "--- Policy Tests (opa test) ---"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
check "All Rego tests pass" \
    docker run --rm -v "$SCRIPT_DIR/policies:/policies" \
        openpolicyagent/opa:0.60.0 test /policies

# ----------------------------------------------------------
echo ""
echo "==========================================="
echo "Results: $PASS passed, $FAIL failed"
echo "==========================================="

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
