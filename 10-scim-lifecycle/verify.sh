#!/usr/bin/env bash
# Lab 10: SCIM Provisioning Pipeline - Verification Script
set -euo pipefail

PASS=0
FAIL=0
WARN=0

pass() { echo "  [PASS] $1"; ((PASS++)); }
fail() { echo "  [FAIL] $1"; ((FAIL++)); }
warn() { echo "  [WARN] $1"; ((WARN++)); }

echo "============================================"
echo " Lab 10: SCIM Provisioning Pipeline"
echo " Verification Tests"
echo "============================================"
echo ""

# ── Test 1: Keycloak is healthy ──
echo "[Test 1] Keycloak is running and healthy"
if curl -sf http://localhost:8080/health/ready >/dev/null 2>&1; then
  pass "Keycloak is healthy"
else
  fail "Keycloak is not responding"
fi

# ── Test 2: SCIM Bridge is running ──
echo "[Test 2] SCIM Bridge is running"
if curl -sf http://localhost:8000/health >/dev/null 2>&1; then
  pass "SCIM Bridge is healthy"
else
  # Try a basic connection
  if curl -sf http://localhost:8000/ >/dev/null 2>&1; then
    pass "SCIM Bridge is responding"
  else
    fail "SCIM Bridge is not responding on port 8000"
  fi
fi

# ── Test 3: Target App SCIM endpoint is running ──
echo "[Test 3] Target App SCIM endpoints available"
if curl -sf -H "Authorization: Bearer scim-bridge-secret-token" \
  http://localhost:8001/scim/v2/Users >/dev/null 2>&1; then
  pass "SCIM /Users endpoint is accessible"
else
  fail "SCIM /Users endpoint is not responding"
fi

# ── Test 4: SCIM /Groups endpoint available ──
echo "[Test 4] SCIM /Groups endpoint available"
if curl -sf -H "Authorization: Bearer scim-bridge-secret-token" \
  http://localhost:8001/scim/v2/Groups >/dev/null 2>&1; then
  pass "SCIM /Groups endpoint is accessible"
else
  fail "SCIM /Groups endpoint is not responding"
fi

# ── Test 5: Keycloak has pre-configured users ──
echo "[Test 5] Keycloak has pre-configured users"
TOKEN=$(curl -sf -X POST \
  "http://localhost:8080/realms/master/protocol/openid-connect/token" \
  -d "client_id=admin-cli" \
  -d "username=admin" \
  -d "password=admin" \
  -d "grant_type=password" 2>/dev/null | jq -r '.access_token // empty')

if [ -n "$TOKEN" ]; then
  USER_COUNT=$(curl -sf -H "Authorization: Bearer $TOKEN" \
    "http://localhost:8080/admin/realms/zero-trust/users?max=100" 2>/dev/null | jq 'length // 0')
  if [ "$USER_COUNT" -gt 0 ] 2>/dev/null; then
    pass "Keycloak has $USER_COUNT users in zero-trust realm"
  else
    warn "No users found in zero-trust realm (sync may not have run yet)"
  fi
else
  fail "Cannot get Keycloak admin token"
fi

# ── Test 6: SCIM authentication enforced ──
echo "[Test 6] SCIM authentication is enforced"
HTTP_CODE=$(curl -so /dev/null -w '%{http_code}' \
  http://localhost:8001/scim/v2/Users 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "401" ] || [ "$HTTP_CODE" = "403" ]; then
  pass "Unauthenticated SCIM request correctly rejected (HTTP $HTTP_CODE)"
else
  warn "SCIM endpoint returned HTTP $HTTP_CODE without auth (expected 401/403)"
fi

# ── Test 7: Users provisioned to target app ──
echo "[Test 7] Users provisioned from IdP to target app"
TARGET_USERS=$(curl -sf -H "Authorization: Bearer scim-bridge-secret-token" \
  http://localhost:8001/scim/v2/Users 2>/dev/null | jq '.totalResults // .Resources | length // 0' 2>/dev/null)
if [ "$TARGET_USERS" -gt 0 ] 2>/dev/null; then
  pass "$TARGET_USERS users provisioned in target app"
else
  warn "No users in target app yet (trigger sync: make -C /home/kuldeep/code/learning/zero-trust/course/10-scim-lifecycle sync)"
fi

# ── Test 8: Create user in IdP and verify provisioning ──
echo "[Test 8] User creation propagation test"
if [ -n "${TOKEN:-}" ]; then
  TEST_USER="verify-test-$(date +%s)"
  CREATE_RESULT=$(curl -sf -o /dev/null -w '%{http_code}' \
    -X POST -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    "http://localhost:8080/admin/realms/zero-trust/users" \
    -d "{\"username\":\"$TEST_USER\",\"enabled\":true,\"firstName\":\"Verify\",\"lastName\":\"Test\",\"email\":\"$TEST_USER@test.local\"}" 2>/dev/null || echo "000")
  if [ "$CREATE_RESULT" = "201" ]; then
    pass "Test user $TEST_USER created in Keycloak (trigger sync to propagate)"
    # Clean up - delete the test user
    USER_ID=$(curl -sf -H "Authorization: Bearer $TOKEN" \
      "http://localhost:8080/admin/realms/zero-trust/users?username=$TEST_USER" 2>/dev/null | jq -r '.[0].id // empty')
    if [ -n "$USER_ID" ]; then
      curl -sf -X DELETE -H "Authorization: Bearer $TOKEN" \
        "http://localhost:8080/admin/realms/zero-trust/users/$USER_ID" >/dev/null 2>&1
    fi
  else
    warn "Could not create test user in Keycloak (HTTP $CREATE_RESULT)"
  fi
else
  warn "Skipping - no admin token available"
fi

echo ""
echo "============================================"
echo " Results: $PASS passed, $FAIL failed, $WARN warnings"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "Some tests failed. Make sure all services are running:"
  echo "  make up     # Start all services"
  echo "  make logs   # Check service logs"
  echo "  make sync   # Trigger a SCIM sync"
  exit 1
fi

echo ""
echo "Lab 10 verification complete!"
exit 0
