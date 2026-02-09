#!/usr/bin/env bash
# verify.sh - Automated verification for Lab 05: Zero-Trust SSH
#
# Tests:
#   1. SSH CA (step-ca) is running
#   2. SSH servers are running
#   3. Can issue user certificates
#   4. Certificate-based SSH login works
#   5. Wrong principal is rejected
#   6. Certificate details are correct

set -euo pipefail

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

echo "============================================="
echo "  Lab 05: Zero-Trust SSH Verification"
echo "============================================="
echo ""

# ── Test 1: SSH CA is running ──────────────────
echo "-- Test 1: SSH CA (step-ca) is running"
CA_HEALTH=$(docker exec ssh-ca step ca health \
  --ca-url https://localhost:9443 \
  --root /home/step/certs/root_ca.crt 2>/dev/null || echo "unhealthy")
if echo "${CA_HEALTH}" | grep -q "ok"; then
  pass "step-ca is healthy"
else
  fail "step-ca health check failed: ${CA_HEALTH}"
fi

# ── Test 2: SSH servers are running ─────────────
echo "-- Test 2: SSH servers are running"
for SERVER in ssh-server-1 ssh-server-2; do
  if docker exec "${SERVER}" pgrep sshd > /dev/null 2>&1; then
    pass "${SERVER} sshd is running"
  else
    fail "${SERVER} sshd is not running"
  fi
done

# ── Test 3: Issue user certificates ─────────────
echo "-- Test 3: Issue user certificates"

# Issue cert for alice with admin,developer principals
ALICE_CERT=$(docker exec ssh-client bash /scripts/issue-user-cert.sh alice admin,developer 5m 2>&1)
if echo "${ALICE_CERT}" | grep -q "successfully"; then
  pass "Issued certificate for alice (admin,developer)"
else
  fail "Failed to issue certificate for alice"
fi

# Issue cert for bob with developer principal
BOB_CERT=$(docker exec ssh-client bash /scripts/issue-user-cert.sh bob developer 5m 2>&1)
if echo "${BOB_CERT}" | grep -q "successfully"; then
  pass "Issued certificate for bob (developer)"
else
  fail "Failed to issue certificate for bob"
fi

# ── Test 4: Certificate-based SSH login works ────
echo "-- Test 4: Certificate-based SSH login works"

# Alice should be able to SSH to server-1 (has admin,developer; server accepts both)
ALICE_SSH1=$(docker exec ssh-client ssh -i /certs/alice \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
  -o ConnectTimeout=5 \
  alice@ssh-server-1 "whoami" 2>/dev/null || echo "FAILED")
if [ "${ALICE_SSH1}" = "alice" ]; then
  pass "alice can SSH to ssh-server-1 (cert auth)"
else
  fail "alice cannot SSH to ssh-server-1: got '${ALICE_SSH1}'"
fi

# Alice should be able to SSH to server-2 (has admin; server requires admin)
ALICE_SSH2=$(docker exec ssh-client ssh -i /certs/alice \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
  -o ConnectTimeout=5 \
  alice@ssh-server-2 "whoami" 2>/dev/null || echo "FAILED")
if [ "${ALICE_SSH2}" = "alice" ]; then
  pass "alice can SSH to ssh-server-2 (admin principal)"
else
  fail "alice cannot SSH to ssh-server-2: got '${ALICE_SSH2}'"
fi

# Bob should be able to SSH to server-1 (has developer; server accepts developer)
BOB_SSH1=$(docker exec ssh-client ssh -i /certs/bob \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
  -o ConnectTimeout=5 \
  bob@ssh-server-1 "whoami" 2>/dev/null || echo "FAILED")
if [ "${BOB_SSH1}" = "bob" ]; then
  pass "bob can SSH to ssh-server-1 (developer principal)"
else
  fail "bob cannot SSH to ssh-server-1: got '${BOB_SSH1}'"
fi

# ── Test 5: Wrong principal is rejected ──────────
echo "-- Test 5: Wrong principal is rejected"

# Bob has only developer. Server-2 requires admin. Should fail.
BOB_SSH2=$(docker exec ssh-client ssh -i /certs/bob \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
  -o ConnectTimeout=5 -o BatchMode=yes \
  bob@ssh-server-2 "whoami" 2>&1 || echo "REJECTED")
if echo "${BOB_SSH2}" | grep -qi "REJECTED\|denied\|permission\|refused\|no matching"; then
  pass "bob correctly rejected from ssh-server-2 (wrong principal)"
else
  # If bob got through, that's a failure
  if [ "${BOB_SSH2}" = "bob" ]; then
    fail "bob should NOT be able to SSH to ssh-server-2 (admin-only) but got in"
  else
    pass "bob rejected from ssh-server-2 (response: ${BOB_SSH2})"
  fi
fi

# ── Test 6: Certificate details are correct ──────
echo "-- Test 6: Certificate details are correct"
CERT_INFO=$(docker exec ssh-client ssh-keygen -L -f /certs/alice-cert.pub 2>/dev/null || echo "")
if echo "${CERT_INFO}" | grep -q "Type:.*user"; then
  pass "Certificate type is 'user'"
else
  fail "Certificate type check failed"
fi

if echo "${CERT_INFO}" | grep -q "Key ID:.*alice"; then
  pass "Certificate Key ID contains 'alice'"
else
  fail "Certificate Key ID check failed"
fi

if echo "${CERT_INFO}" | grep -q "Principals:"; then
  pass "Certificate has principals defined"
else
  fail "Certificate principals check failed"
fi

# ── Summary ──────────────────────────────────────
echo ""
echo "============================================="
echo "  Results: ${PASS} passed, ${FAIL} failed"
echo "============================================="

if [ ${FAIL} -gt 0 ]; then
  exit 1
fi
echo "All tests passed!"
