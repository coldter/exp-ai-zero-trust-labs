#!/usr/bin/env bash
# test-oidc-flow.sh - Demonstrate OIDC Resource Owner Password flow via curl
#
# This uses the direct access grant (password grant) for CLI demonstration.
# In production, always use Authorization Code Flow with PKCE.
#
# Usage: ./scripts/test-oidc-flow.sh [username] [password]

set -euo pipefail

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM="${KEYCLOAK_REALM:-zero-trust}"
CLIENT_ID="${OIDC_CLIENT_ID:-flask-app}"
CLIENT_SECRET="${OIDC_CLIENT_SECRET:-flask-app-secret}"
USERNAME="${1:-alice}"
PASSWORD="${2:-alice}"

TOKEN_URL="${KEYCLOAK_URL}/realms/${REALM}/protocol/openid-connect/token"

echo "==> Requesting tokens for user '${USERNAME}' from Keycloak..."
echo "    Token endpoint: ${TOKEN_URL}"
echo ""

RESPONSE=$(curl -s -X POST "${TOKEN_URL}" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password" \
  -d "client_id=${CLIENT_ID}" \
  -d "client_secret=${CLIENT_SECRET}" \
  -d "username=${USERNAME}" \
  -d "password=${PASSWORD}" \
  -d "scope=openid profile email")

# Check for errors
if echo "${RESPONSE}" | jq -e '.error' > /dev/null 2>&1; then
  echo "ERROR: Token request failed:"
  echo "${RESPONSE}" | jq .
  exit 1
fi

echo "==> Token response:"
echo "${RESPONSE}" | jq '{
  access_token: .access_token[0:50],
  token_type: .token_type,
  expires_in: .expires_in,
  refresh_expires_in: .refresh_expires_in,
  scope: .scope,
  access_token_full: .access_token
}'

echo ""
echo "==> Decoded access token payload:"
echo "${RESPONSE}" | jq -r '.access_token' | cut -d'.' -f2 | \
  (base64 -d 2>/dev/null || base64 -D 2>/dev/null) | jq .

echo ""
echo "==> Decoded ID token payload:"
echo "${RESPONSE}" | jq -r '.id_token' | cut -d'.' -f2 | \
  (base64 -d 2>/dev/null || base64 -D 2>/dev/null) | jq .
