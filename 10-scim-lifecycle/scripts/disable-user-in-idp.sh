#!/usr/bin/env bash
# disable-user-in-idp.sh - Disable (deprovision) a user in Keycloak
#
# Usage: disable-user-in-idp.sh <username>

set -euo pipefail

USERNAME="${1:?Usage: $0 <username>}"

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM="zero-trust"

echo "==> Disabling user '${USERNAME}' in Keycloak..."

# Get admin token
TOKEN=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password&client_id=admin-cli&username=admin&password=admin" | jq -r '.access_token')

if [ "${TOKEN}" = "null" ] || [ -z "${TOKEN}" ]; then
  echo "ERROR: Failed to get admin token."
  exit 1
fi

AUTH="Authorization: Bearer ${TOKEN}"

# Get user ID
USER_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${USERNAME}" \
  -H "${AUTH}" | jq -r '.[0].id')

if [ -z "${USER_ID}" ] || [ "${USER_ID}" = "null" ]; then
  echo "ERROR: User '${USERNAME}' not found in Keycloak."
  exit 1
fi

# Disable the user
curl -s -o /dev/null -w "%{http_code}" -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${USER_ID}" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d '{"enabled": false}'

echo "    User '${USERNAME}' disabled."
echo "    Trigger a sync to propagate: make sync"
