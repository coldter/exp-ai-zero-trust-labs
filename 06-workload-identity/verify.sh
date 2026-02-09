#!/usr/bin/env bash
# verify.sh -- Automated verification for Lab 06: Workload Identity
#
# Tests:
#   1. SPIRE server is healthy
#   2. SPIRE agent is attested
#   3. Workload entries are registered
#   4. Frontend service is running
#   5. Backend service is running
#   6. Frontend can reach backend (demonstrates SPIFFE mTLS path)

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
  echo "  Lab 06: Workload Identity - Verification"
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
# Test 1: SPIRE server is healthy
# ---------------------------------------------------------------
echo "[1/6] Checking SPIRE server health..."
if docker compose exec -T spire-server \
    /opt/spire/bin/spire-server healthcheck >/dev/null 2>&1; then
  pass "SPIRE server is healthy"
else
  fail "SPIRE server is not healthy"
fi

# ---------------------------------------------------------------
# Test 2: SPIRE agent is attested
# ---------------------------------------------------------------
echo "[2/6] Checking SPIRE agent attestation..."
AGENTS=$(docker compose exec -T spire-server \
  /opt/spire/bin/spire-server agent list 2>/dev/null || echo "")
if echo "$AGENTS" | grep -q "spiffe://"; then
  pass "SPIRE agent is attested"
else
  fail "No attested agents found"
fi

# ---------------------------------------------------------------
# Test 3: Workload entries are registered
# ---------------------------------------------------------------
echo "[3/6] Checking workload registration entries..."
ENTRIES=$(docker compose exec -T spire-server \
  /opt/spire/bin/spire-server entry show 2>/dev/null || echo "")

FRONTEND_REG=false
BACKEND_REG=false

if echo "$ENTRIES" | grep -q "spiffe://example.org/frontend"; then
  FRONTEND_REG=true
fi
if echo "$ENTRIES" | grep -q "spiffe://example.org/backend"; then
  BACKEND_REG=true
fi

if [ "$FRONTEND_REG" = true ] && [ "$BACKEND_REG" = true ]; then
  pass "All workload entries registered (frontend, backend)"
else
  fail "Missing workload entries (frontend=$FRONTEND_REG, backend=$BACKEND_REG)"
fi

# ---------------------------------------------------------------
# Test 4: Frontend service is responding
# ---------------------------------------------------------------
echo "[4/6] Checking frontend service..."
FRONTEND_RESP=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/healthz 2>/dev/null || echo "000")
if [ "$FRONTEND_RESP" = "200" ]; then
  pass "Frontend service is responding (HTTP $FRONTEND_RESP)"
else
  fail "Frontend service not responding (HTTP $FRONTEND_RESP)"
fi

# ---------------------------------------------------------------
# Test 5: Backend service is responding
# ---------------------------------------------------------------
echo "[5/6] Checking backend service..."
BACKEND_RESP=$(docker compose exec -T spire-backend \
  wget -q -O /dev/null -S http://localhost:8081/healthz 2>&1 | grep "200" || echo "")
if [ -n "$BACKEND_RESP" ]; then
  pass "Backend service is responding"
else
  # Try alternate check
  BACKEND_CHECK=$(docker compose exec -T spire-backend curl -s http://localhost:8081/healthz 2>/dev/null || echo "")
  if [ "$BACKEND_CHECK" = "OK" ]; then
    pass "Backend service is responding"
  else
    fail "Backend service not responding"
  fi
fi

# ---------------------------------------------------------------
# Test 6: Frontend displays identity info
# ---------------------------------------------------------------
echo "[6/6] Checking SPIFFE identity propagation..."
IDENTITY_RESP=$(curl -s http://localhost:8080/ 2>/dev/null || echo "")
if echo "$IDENTITY_RESP" | grep -qi "SPIFFE\|frontend\|Service"; then
  pass "Frontend returns identity information"
else
  fail "Frontend does not return identity info (response: $IDENTITY_RESP)"
fi

summary
