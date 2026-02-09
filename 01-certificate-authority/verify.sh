#!/usr/bin/env bash
# verify.sh -- Automated verification for Lab 01: Certificate Authority
#
# Tests:
#   1. step-ca is running and healthy
#   2. Certificates were issued successfully
#   3. mTLS connection succeeds with valid client cert
#   4. Connection without client cert is rejected
#   5. Client proxy can reach the server through mTLS
#   6. Certificate details are correct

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
  echo "  Lab 01: Certificate Authority - Verification"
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
# Test 1: step-ca is running
# ---------------------------------------------------------------
echo "[1/6] Checking step-ca is running..."
if docker compose exec -T step-ca step ca health \
    --ca-url https://localhost:9000 \
    --root /home/step/certs/root_ca.crt >/dev/null 2>&1; then
  pass "step-ca is healthy"
else
  fail "step-ca is not responding"
fi

# ---------------------------------------------------------------
# Test 2: Certificates exist in the shared volume
# ---------------------------------------------------------------
echo "[2/6] Checking certificates were issued..."
CERTS_OK=true
for CERT in server.crt server.key client.crt client.key root_ca.crt; do
  if docker compose exec -T curl-client test -f "/certs/$CERT" 2>/dev/null; then
    pass "$CERT exists"
  else
    fail "$CERT is missing"
    CERTS_OK=false
  fi
done

# ---------------------------------------------------------------
# Test 3: mTLS connection with valid client cert succeeds
# ---------------------------------------------------------------
echo "[3/6] Testing mTLS connection with valid client certificate..."
MTLS_RESPONSE=$(docker compose exec -T curl-client \
  curl -s \
    --cacert /certs/root_ca.crt \
    --cert /certs/client.crt \
    --key /certs/client.key \
    https://server:443/ 2>&1) || true

if echo "$MTLS_RESPONSE" | grep -q "mTLS connection successful"; then
  pass "mTLS connection succeeded with valid client cert"
else
  fail "mTLS connection failed (response: $MTLS_RESPONSE)"
fi

# ---------------------------------------------------------------
# Test 4: Connection without client cert is rejected
# ---------------------------------------------------------------
echo "[4/6] Testing connection without client certificate..."
NO_CERT_CODE=$(docker compose exec -T curl-client \
  curl -s -o /dev/null -w "%{http_code}" \
    --cacert /certs/root_ca.crt \
    https://server:443/ 2>&1) || true

if [ "$NO_CERT_CODE" = "400" ] || [ "$NO_CERT_CODE" = "000" ] || [ "$NO_CERT_CODE" = "496" ]; then
  pass "Server rejected connection without client certificate (HTTP $NO_CERT_CODE)"
else
  fail "Expected rejection without client cert, got HTTP $NO_CERT_CODE"
fi

# ---------------------------------------------------------------
# Test 5: Client proxy reaches server through mTLS
# ---------------------------------------------------------------
echo "[5/6] Testing client proxy -> server mTLS path..."
PROXY_RESPONSE=$(docker compose exec -T curl-client \
  curl -s http://client:80/ 2>&1) || true

if echo "$PROXY_RESPONSE" | grep -q "mTLS connection successful"; then
  pass "Client proxy successfully connects to server via mTLS"
else
  fail "Client proxy could not reach server (response: $PROXY_RESPONSE)"
fi

# ---------------------------------------------------------------
# Test 6: CA can issue a new certificate on demand
# ---------------------------------------------------------------
echo "[6/6] Testing on-demand certificate issuance..."
ISSUE_RESULT=$(docker compose exec -T step-ca \
  step ca certificate \
    "test-service" /tmp/test.crt /tmp/test.key \
    --provisioner admin \
    --provisioner-password-file /home/step/secrets/password \
    --ca-url https://localhost:9000 \
    --root /home/step/certs/root_ca.crt \
    --not-after 1h \
    --force 2>&1) || true

if docker compose exec -T step-ca test -f /tmp/test.crt 2>/dev/null; then
  pass "On-demand certificate issuance works"
else
  fail "Could not issue certificate on demand ($ISSUE_RESULT)"
fi

summary
