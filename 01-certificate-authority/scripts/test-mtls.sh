#!/bin/sh
# test-mtls.sh -- Test mTLS connections from the curl container
#
# This script demonstrates different mTLS scenarios:
#   1. Successful mTLS connection (client presents valid cert)
#   2. Failed connection without client cert
#   3. Inspecting the server certificate

set -e

CA_ROOT="/certs/root_ca.crt"
CLIENT_CERT="/certs/client.crt"
CLIENT_KEY="/certs/client.key"
SERVER_URL="https://server:443"

echo "============================================"
echo "  mTLS Connection Tests"
echo "============================================"
echo ""

# Test 1: Successful mTLS connection
echo "--- Test 1: mTLS with valid client certificate ---"
echo ""
RESPONSE=$(curl -s \
  --cacert "$CA_ROOT" \
  --cert "$CLIENT_CERT" \
  --key "$CLIENT_KEY" \
  "$SERVER_URL/" 2>&1) || true
echo "$RESPONSE"
echo ""

if echo "$RESPONSE" | grep -q "mTLS connection successful"; then
  echo "PASS: mTLS connection succeeded with valid client cert"
else
  echo "FAIL: Expected successful mTLS connection"
  exit 1
fi
echo ""

# Test 2: Connection WITHOUT client cert (should fail)
echo "--- Test 2: Connection without client certificate ---"
echo ""
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
  --cacert "$CA_ROOT" \
  "$SERVER_URL/" 2>&1) || true
echo "HTTP response code: $HTTP_CODE"

if [ "$HTTP_CODE" = "400" ] || [ "$HTTP_CODE" = "000" ] || [ "$HTTP_CODE" = "496" ]; then
  echo "PASS: Server rejected connection without client certificate"
else
  echo "FAIL: Expected rejection without client cert (got $HTTP_CODE)"
  exit 1
fi
echo ""

# Test 3: Inspect server certificate
echo "--- Test 3: Inspect server certificate ---"
echo ""
echo | openssl s_client -connect server:443 -CAfile "$CA_ROOT" 2>/dev/null | \
  openssl x509 -noout -subject -issuer -dates -ext subjectAltName 2>/dev/null || \
  echo "(openssl not available in curl container - this is expected)"
echo ""

echo "============================================"
echo "  All mTLS tests passed!"
echo "============================================"
