#!/usr/bin/env bash
# update-user-in-idp.sh - Update a user attribute in Keycloak
#
# Usage: update-user-in-idp.sh <username> <field> <value>
#
# Fields: email, firstName, lastName
#
# Examples:
#   update-user-in-idp.sh dave email dave-new@zero-trust.lab
#   update-user-in-idp.sh bob firstName Robert

set -euo pipefail

USERNAME="${1:?Usage: $0 <username> <field> <value>}"
FIELD="${2:?Usage: $0 <username> <field> <value>}"
VALUE="${3:?Usage: $0 <username> <field> <value>}"

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM="zero-trust"

echo "==> Updating ${FIELD}='${VALUE}' for user '${USERNAME}' in Keycloak..."

# Get admin token
TOKEN=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password&client_id=admin-cli&username=admin&password=admin" | jq -r '.access_token')

AUTH="Authorization: Bearer ${TOKEN}"

# Get user
USER_JSON=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${USERNAME}" \
  -H "${AUTH}")

USER_ID=$(echo "${USER_JSON}" | jq -r '.[0].id')
if [ -z "${USER_ID}" ] || [ "${USER_ID}" = "null" ]; then
  echo "ERROR: User '${USERNAME}' not found."
  exit 1
fi

# Update the field
curl -s -o /dev/null -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${USER_ID}" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d "{\"${FIELD}\": \"${VALUE}\"}"

echo "    Updated successfully."
echo "    Trigger a sync to propagate: make sync"
