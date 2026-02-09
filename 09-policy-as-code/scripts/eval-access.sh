#!/usr/bin/env bash
# =============================================================
# eval-access.sh - Test specific access queries against OPA
# =============================================================

set -euo pipefail

OPA_URL="${OPA_URL:-http://127.0.0.1:8181}"

echo "=== Evaluating Access Queries ==="
echo ""

query_opa() {
    local desc="$1" package="$2" input="$3"
    local result
    result=$(curl -sf -X POST "$OPA_URL/v1/data/$package/allow" \
        -d "{\"input\": $input}" 2>/dev/null | jq -r .result)
    printf "  %-50s -> %s\n" "$desc" "${result:-false}"
}

echo "--- RBAC Queries ---"
query_opa "admin / read"      "authz" '{"user":"alice","role":"admin","action":"read","resource":"docs"}'
query_opa "admin / delete"    "authz" '{"user":"alice","role":"admin","action":"delete","resource":"docs"}'
query_opa "developer / read"  "authz" '{"user":"bob","role":"developer","action":"read","resource":"docs"}'
query_opa "developer / delete" "authz" '{"user":"bob","role":"developer","action":"delete","resource":"docs"}'
query_opa "viewer / read"     "authz" '{"user":"carol","role":"viewer","action":"read","resource":"docs"}'
query_opa "viewer / write"    "authz" '{"user":"carol","role":"viewer","action":"write","resource":"docs"}'
query_opa "unknown role"      "authz" '{"user":"eve","role":"hacker","action":"read","resource":"docs"}'

echo ""
echo "--- ABAC Queries ---"
query_opa "finance reads finance/internal"       "abac" '{"user":"carol","department":"finance","clearance_level":"internal","action":"read","resource":{"type":"report","department":"finance","sensitivity":"internal"}}'
query_opa "engineering reads finance/confidential" "abac" '{"user":"dave","department":"engineering","clearance_level":"confidential","action":"read","resource":{"type":"report","department":"finance","sensitivity":"confidential"}}'
query_opa "anyone reads public"                    "abac" '{"user":"anyone","department":"hr","clearance_level":"public","action":"read","resource":{"type":"page","department":"eng","sensitivity":"public"}}'

echo ""
echo "--- Network Queries ---"
query_opa "frontend -> api-gateway:8080"    "network" '{"source":"frontend","destination":"api-gateway","port":8080}'
query_opa "frontend -> database:5432"       "network" '{"source":"frontend","destination":"database","port":5432}'
query_opa "api-gateway -> user-service:8080" "network" '{"source":"api-gateway","destination":"user-service","port":8080}'
query_opa "user-service -> payment:8080"     "network" '{"source":"user-service","destination":"payment-service","port":8080}'
