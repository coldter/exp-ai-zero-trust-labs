#!/usr/bin/env bash
# Lab 15: Incident Response & Break-Glass Drill - Verification
set -euo pipefail

PASS=0
FAIL=0

pass() { echo "  [PASS] $1"; ((PASS++)); }
fail() { echo "  [FAIL] $1"; ((FAIL++)); }

echo "============================================"
echo " Lab 15: Incident Response & Break-Glass"
echo " Verification Tests"
echo "============================================"
echo ""

# Test 1: Auth server healthy
echo "[Test 1] Auth server is healthy"
if curl -sf http://localhost:8080/health >/dev/null 2>&1; then
  pass "Auth server healthy"
else
  fail "Auth server not responding"
fi

# Test 2: API service healthy
echo "[Test 2] API service is healthy"
if curl -sf http://localhost:8081/health >/dev/null 2>&1; then
  pass "API service healthy"
else
  fail "API service not responding"
fi

# Test 3: Vault is running
echo "[Test 3] Vault is running and initialized"
if curl -sf http://localhost:8200/v1/sys/health >/dev/null 2>&1; then
  pass "Vault is healthy"
else
  fail "Vault not responding"
fi

# Test 4: Loki is running
echo "[Test 4] Loki log aggregation is running"
if curl -sf http://localhost:3100/ready >/dev/null 2>&1; then
  pass "Loki is ready"
else
  fail "Loki not responding"
fi

# Test 5: Grafana is running
echo "[Test 5] Grafana dashboards available"
if curl -sf http://localhost:3000/api/health >/dev/null 2>&1; then
  pass "Grafana is healthy"
else
  fail "Grafana not responding"
fi

# Test 6: Authentication works
echo "[Test 6] Authentication flow works"
TOKEN=$(curl -sf http://localhost:8080/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"alice","password":"alice123"}' 2>/dev/null | jq -r '.token // empty')
if [ -n "$TOKEN" ]; then
  pass "Can authenticate and get token"
else
  fail "Authentication failed"
fi

# Test 7: API authorization works
echo "[Test 7] API authorization enforced"
if [ -n "${TOKEN:-}" ]; then
  RESULT=$(curl -sf -H "Authorization: Bearer $TOKEN" http://localhost:8081/api/me 2>/dev/null | jq -r '.username // empty')
  if [ "$RESULT" = "alice" ]; then
    pass "API returns correct identity"
  else
    fail "API authorization not working"
  fi
else
  fail "No token available for API test"
fi

# Test 8: Unauthenticated access blocked
echo "[Test 8] Unauthenticated access blocked"
HTTP_CODE=$(curl -so /dev/null -w '%{http_code}' http://localhost:8081/api/users 2>/dev/null || echo "000")
if [ "$HTTP_CODE" = "401" ]; then
  pass "Unauthenticated request correctly rejected"
else
  fail "Expected 401, got $HTTP_CODE"
fi

# Test 9: Vault break-glass credentials exist
echo "[Test 9] Break-glass credentials in Vault"
BG_RESULT=$(curl -sf -H "X-Vault-Token: ir-root-token" \
  http://localhost:8200/v1/break-glass/data/emergency-admin 2>/dev/null | jq -r '.data.data.username // empty')
if [ "$BG_RESULT" = "emergency-admin" ]; then
  pass "Break-glass credentials configured"
else
  fail "Break-glass credentials not found in Vault"
fi

# Test 10: Containment scripts work
echo "[Test 10] Containment tooling functional"
SESSIONS=$(curl -sf http://localhost:8080/auth/active-sessions 2>/dev/null | jq -r '.count // -1')
if [ "$SESSIONS" -ge 0 ] 2>/dev/null; then
  pass "Session listing works ($SESSIONS active)"
else
  fail "Cannot list active sessions"
fi

echo ""
echo "============================================"
echo " Results: $PASS passed, $FAIL failed"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "Some tests failed. Ensure all services are running: make up"
  exit 1
fi

echo ""
echo "All checks passed! Ready to run drills:"
echo "  make drill-1   # Compromised service account"
echo "  make drill-2   # Break-glass emergency access"
echo "  make drill-3   # Data exfiltration detection"
exit 0
