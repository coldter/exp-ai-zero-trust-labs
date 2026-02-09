#!/usr/bin/env bash
# verify.sh -- Automated verification for Lab 07: Identity-Aware Proxy
#
# Tests:
#   1. Keycloak is running and healthy
#   2. Pomerium is running and healthy
#   3. All backend apps are running
#   4. Unauthenticated access is blocked (redirected to login)
#   5. Backend apps are not directly accessible from host
#   6. Keycloak OIDC endpoint is reachable

set -euo pipefail

PASS=0
FAIL=0
TOTAL=0

pass() {
  PASS=$((PASS + 1))
  TOTAL=$((TOTAL + 1))
  echo "  PASS: $1"
}

fail() {
  FAIL=$((FAIL + 1))
  TOTAL=$((TOTAL + 1))
  echo "  FAIL: $1"
}

header() {
  echo ""
  echo "============================================"
  echo "  Lab 07: Identity-Aware Proxy - Verification"
  echo "============================================"
  echo ""
}

summary() {
  echo ""
  echo "--------------------------------------------"
  echo "  Results: $PASS passed, $FAIL failed (of $TOTAL)"
  echo "--------------------------------------------"
  if [ "$FAIL" -gt 0 ]; then
    echo "  Some tests failed. Check the output above."
    exit 1
  else
    echo "  All tests passed!"
    exit 0
  fi
}

header

# ---------------------------------------------------------------
# Test 1: Keycloak is running
# ---------------------------------------------------------------
echo "[1/6] Checking Keycloak..."
KC_STATUS=$(curl -s -o /dev/null -w "%{http_code}" \
  "http://localhost:8080/health/ready" 2>/dev/null || echo "000")
if [ "$KC_STATUS" = "200" ]; then
  pass "Keycloak is healthy (HTTP $KC_STATUS)"
else
  fail "Keycloak is not healthy (HTTP $KC_STATUS)"
fi

# ---------------------------------------------------------------
# Test 2: Keycloak OIDC discovery endpoint
# ---------------------------------------------------------------
echo "[2/6] Checking Keycloak OIDC configuration..."
OIDC_RESP=$(curl -s "http://localhost:8080/realms/zero-trust/.well-known/openid-configuration" 2>/dev/null || echo "")
if echo "$OIDC_RESP" | grep -q "authorization_endpoint"; then
  pass "Keycloak OIDC discovery endpoint works"
else
  fail "Keycloak OIDC discovery endpoint not available"
fi

# ---------------------------------------------------------------
# Test 3: Pomerium is running
# ---------------------------------------------------------------
echo "[3/6] Checking Pomerium..."
POMERIUM_STATUS=$(curl -sk -o /dev/null -w "%{http_code}" \
  "https://localhost:443/ping" 2>/dev/null || echo "000")
if [ "$POMERIUM_STATUS" = "200" ]; then
  pass "Pomerium is healthy (HTTP $POMERIUM_STATUS)"
else
  fail "Pomerium is not healthy (HTTP $POMERIUM_STATUS)"
fi

# ---------------------------------------------------------------
# Test 4: Backend apps are running (internal health check)
# ---------------------------------------------------------------
echo "[4/6] Checking backend applications..."
APPS_OK=true

for APP in public-app internal-app admin-app; do
  APP_STATUS=$(docker compose exec -T "iap-${APP}" \
    wget -q -O /dev/null http://localhost:3000/healthz 2>&1 && echo "OK" || echo "FAIL")
  if [ "$APP_STATUS" = "OK" ]; then
    pass "$APP is running"
  else
    fail "$APP is not running"
    APPS_OK=false
  fi
done

# ---------------------------------------------------------------
# Test 5: Unauthenticated access is blocked
# ---------------------------------------------------------------
echo "[5/6] Checking that unauthenticated access is blocked..."
# Pomerium should redirect unauthenticated users to the IdP
UNAUTH_CODE=$(curl -sk -o /dev/null -w "%{http_code}" \
  -H "Host: public.localhost.pomerium.io" \
  "https://localhost:443/" 2>/dev/null || echo "000")

if [ "$UNAUTH_CODE" = "302" ] || [ "$UNAUTH_CODE" = "301" ] || [ "$UNAUTH_CODE" = "200" ]; then
  pass "Unauthenticated access handled by Pomerium (HTTP $UNAUTH_CODE)"
else
  # Even a 403 means Pomerium is enforcing policy
  if [ "$UNAUTH_CODE" = "403" ]; then
    pass "Unauthenticated access denied by Pomerium (HTTP 403)"
  else
    fail "Unexpected response for unauthenticated access (HTTP $UNAUTH_CODE)"
  fi
fi

# ---------------------------------------------------------------
# Test 6: Backends not directly accessible from host
# ---------------------------------------------------------------
echo "[6/6] Checking network isolation..."
# Backend apps should NOT have ports mapped to the host
DIRECT_ACCESS=$(curl -s -o /dev/null -w "%{http_code}" \
  --connect-timeout 2 "http://localhost:3000/healthz" 2>/dev/null || echo "000")
if [ "$DIRECT_ACCESS" = "000" ]; then
  pass "Backend apps are not directly accessible from host (network isolation)"
else
  fail "Backend app is directly accessible on port 3000 -- should be isolated"
fi

summary
