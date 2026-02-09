#!/usr/bin/env bash
# create-user-in-idp.sh - Create a user in Keycloak
#
# Usage: create-user-in-idp.sh <username> <email> [group]
#
# Examples:
#   create-user-in-idp.sh dave dave@zero-trust.lab developer
#   create-user-in-idp.sh eve eve@zero-trust.lab contractor

set -euo pipefail

USERNAME="${1:?Usage: $0 <username> <email> [group]}"
EMAIL="${2:?Usage: $0 <username> <email> [group]}"
GROUP="${3:-}"

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM="zero-trust"

echo "==> Creating user '${USERNAME}' in Keycloak..."

# Get admin token
TOKEN=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password&client_id=admin-cli&username=admin&password=admin" | jq -r '.access_token')

if [ "${TOKEN}" = "null" ] || [ -z "${TOKEN}" ]; then
  echo "ERROR: Failed to get admin token. Is Keycloak running?"
  exit 1
fi

AUTH="Authorization: Bearer ${TOKEN}"

# Create the user
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/users" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d '{
    "username": "'"${USERNAME}"'",
    "email": "'"${EMAIL}"'",
    "firstName": "'"${USERNAME^}"'",
    "lastName": "User",
    "enabled": true,
    "emailVerified": true,
    "credentials": [{"type": "password", "value": "'"${USERNAME}"'", "temporary": false}]
  }')

if [ "${HTTP_CODE}" = "201" ]; then
  echo "    User '${USERNAME}' created successfully."
elif [ "${HTTP_CODE}" = "409" ]; then
  echo "    User '${USERNAME}' already exists."
else
  echo "    ERROR: Failed to create user (HTTP ${HTTP_CODE})"
  exit 1
fi

# Add to group if specified
if [ -n "${GROUP}" ]; then
  # Get user ID
  USER_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${USERNAME}" \
    -H "${AUTH}" | jq -r '.[0].id')

  # Get group ID
  GROUP_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/groups?search=${GROUP}" \
    -H "${AUTH}" | jq -r '.[0].id')

  if [ -n "${GROUP_ID}" ] && [ "${GROUP_ID}" != "null" ]; then
    curl -s -o /dev/null -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${USER_ID}/groups/${GROUP_ID}" \
      -H "${AUTH}"
    echo "    Added to group '${GROUP}'."
  else
    echo "    WARNING: Group '${GROUP}' not found."
  fi
fi

echo "==> Done."
