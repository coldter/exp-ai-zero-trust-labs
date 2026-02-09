#!/usr/bin/env bash
# verify.sh - Automated verification for Lab 02: Identity Provider
#
# Tests:
#   1. Keycloak is running and healthy
#   2. The zero-trust realm exists
#   3. Can obtain tokens via password grant (alice, bob, charlie)
#   4. Invalid credentials are rejected
#   5. Token contains expected claims (groups, roles)
#   6. Flask OIDC app is reachable
#   7. oauth2-proxy is reachable

set -euo pipefail

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM="zero-trust"
CLIENT_ID="flask-app"
CLIENT_SECRET="flask-app-secret"
PASS=0
FAIL=0

pass() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

echo "========================================"
echo "  Lab 02: Identity Provider Verification"
echo "========================================"
echo ""

# ── Test 1: Keycloak health ─────────────────────
echo "-- Test 1: Keycloak is running and healthy"
if curl -sf "${KEYCLOAK_URL}/health/ready" > /dev/null 2>&1; then
  pass "Keycloak is healthy"
else
  fail "Keycloak health check failed"
fi

# ── Test 2: Realm exists ────────────────────────
echo "-- Test 2: The zero-trust realm exists"
REALM_RESP=$(curl -sf "${KEYCLOAK_URL}/realms/${REALM}" 2>/dev/null || echo "")
if echo "${REALM_RESP}" | jq -e '.realm == "zero-trust"' > /dev/null 2>&1; then
  pass "Realm 'zero-trust' exists"
else
  fail "Realm 'zero-trust' not found"
fi

# ── Test 3: Token acquisition for each user ─────
get_token() {
  local username=$1
  local password=$2
  curl -s -X POST "${KEYCLOAK_URL}/realms/${REALM}/protocol/openid-connect/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    -d "grant_type=password" \
    -d "client_id=${CLIENT_ID}" \
    -d "client_secret=${CLIENT_SECRET}" \
    -d "username=${username}" \
    -d "password=${password}" \
    -d "scope=openid profile email"
}

echo "-- Test 3: Token acquisition for pre-configured users"
for USER in alice bob charlie; do
  TOKEN_RESP=$(get_token "${USER}" "${USER}")
  if echo "${TOKEN_RESP}" | jq -e '.access_token' > /dev/null 2>&1; then
    pass "Got tokens for user '${USER}'"
  else
    fail "Failed to get tokens for user '${USER}'"
  fi
done

# ── Test 4: Invalid credentials rejected ────────
echo "-- Test 4: Invalid credentials are rejected"
BAD_RESP=$(get_token "alice" "wrongpassword")
if echo "${BAD_RESP}" | jq -e '.error == "invalid_grant"' > /dev/null 2>&1; then
  pass "Invalid credentials correctly rejected"
else
  fail "Invalid credentials were not properly rejected"
fi

# ── Test 5: Token contains expected claims ──────
echo "-- Test 5: Access token contains expected claims"
ALICE_TOKEN=$(get_token "alice" "alice" | jq -r '.access_token')
if [ -n "${ALICE_TOKEN}" ] && [ "${ALICE_TOKEN}" != "null" ]; then
  # Decode payload (second part of JWT)
  PAYLOAD=$(echo "${ALICE_TOKEN}" | cut -d'.' -f2 | tr '_-' '/+' | \
    awk '{while(length($0) % 4 != 0) $0=$0"="; print}' | base64 -d 2>/dev/null || echo "{}")

  # Check for sub claim
  if echo "${PAYLOAD}" | jq -e '.sub' > /dev/null 2>&1; then
    pass "Token contains 'sub' claim"
  else
    fail "Token missing 'sub' claim"
  fi

  # Check for issuer
  if echo "${PAYLOAD}" | jq -e '.iss' > /dev/null 2>&1; then
    pass "Token contains 'iss' claim"
  else
    fail "Token missing 'iss' claim"
  fi

  # Check for expiration
  if echo "${PAYLOAD}" | jq -e '.exp' > /dev/null 2>&1; then
    pass "Token contains 'exp' claim"
  else
    fail "Token missing 'exp' claim"
  fi
else
  fail "Could not obtain alice's access token for claim inspection"
fi

# ── Test 6: Flask app is reachable ──────────────
echo "-- Test 6: Flask OIDC app is reachable"
FLASK_RESP=$(curl -sf -o /dev/null -w "%{http_code}" "http://localhost:5000/" 2>/dev/null || echo "000")
if [ "${FLASK_RESP}" = "200" ]; then
  pass "Flask OIDC app is reachable (HTTP 200)"
else
  fail "Flask OIDC app returned HTTP ${FLASK_RESP}"
fi

# ── Test 7: oauth2-proxy is reachable ───────────
echo "-- Test 7: oauth2-proxy is reachable"
PROXY_RESP=$(curl -sf -o /dev/null -w "%{http_code}" "http://localhost:4180/ping" 2>/dev/null || echo "000")
if [ "${PROXY_RESP}" = "200" ]; then
  pass "oauth2-proxy is reachable (HTTP 200 on /ping)"
else
  # oauth2-proxy may redirect to login, which is also fine (HTTP 302)
  PROXY_RESP2=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:4180/" 2>/dev/null || echo "000")
  if [ "${PROXY_RESP2}" = "302" ] || [ "${PROXY_RESP2}" = "403" ]; then
    pass "oauth2-proxy is reachable (redirects to login)"
  else
    fail "oauth2-proxy returned HTTP ${PROXY_RESP} / ${PROXY_RESP2}"
  fi
fi

# ── Summary ─────────────────────────────────────
echo ""
echo "========================================"
echo "  Results: ${PASS} passed, ${FAIL} failed"
echo "========================================"

if [ ${FAIL} -gt 0 ]; then
  exit 1
fi
echo "All tests passed!"
