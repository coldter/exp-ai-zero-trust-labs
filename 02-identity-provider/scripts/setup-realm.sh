#!/usr/bin/env bash
# setup-realm.sh - Configure Keycloak realm using the Admin REST API
#
# This script is an alternative to the realm-export.json import.
# It demonstrates how to programmatically configure Keycloak.
#
# The lab normally uses auto-import, so this script is for learning purposes.

set -euo pipefail

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
ADMIN_USER="${KEYCLOAK_ADMIN:-admin}"
ADMIN_PASS="${KEYCLOAK_ADMIN_PASSWORD:-admin}"
REALM="zero-trust"

echo "==> Getting admin access token..."
ADMIN_TOKEN=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password" \
  -d "client_id=admin-cli" \
  -d "username=${ADMIN_USER}" \
  -d "password=${ADMIN_PASS}" | jq -r '.access_token')

if [ "${ADMIN_TOKEN}" = "null" ] || [ -z "${ADMIN_TOKEN}" ]; then
  echo "ERROR: Failed to get admin token. Is Keycloak running?"
  exit 1
fi

AUTH="Authorization: Bearer ${ADMIN_TOKEN}"

echo "==> Creating realm '${REALM}'..."
curl -s -o /dev/null -w "%{http_code}" -X POST "${KEYCLOAK_URL}/admin/realms" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d '{
    "realm": "'"${REALM}"'",
    "enabled": true,
    "sslRequired": "none",
    "registrationAllowed": false
  }'
echo ""

echo "==> Creating groups..."
for GROUP in admin developer contractor; do
  curl -s -o /dev/null -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/groups" \
    -H "${AUTH}" \
    -H "Content-Type: application/json" \
    -d '{"name": "'"${GROUP}"'"}'
  echo "    Created group: ${GROUP}"
done

echo "==> Creating users..."
create_user() {
  local username=$1
  local email=$2
  local firstname=$3
  local lastname=$4
  local password=$5
  local group=$6

  # Create user
  curl -s -o /dev/null -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/users" \
    -H "${AUTH}" \
    -H "Content-Type: application/json" \
    -d '{
      "username": "'"${username}"'",
      "email": "'"${email}"'",
      "firstName": "'"${firstname}"'",
      "lastName": "'"${lastname}"'",
      "enabled": true,
      "emailVerified": true,
      "credentials": [{"type": "password", "value": "'"${password}"'", "temporary": false}]
    }'

  # Get user ID
  USER_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${username}" \
    -H "${AUTH}" | jq -r '.[0].id')

  # Get group ID
  GROUP_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/groups?search=${group}" \
    -H "${AUTH}" | jq -r '.[0].id')

  # Add user to group
  curl -s -o /dev/null -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${USER_ID}/groups/${GROUP_ID}" \
    -H "${AUTH}"

  echo "    Created user: ${username} (group: ${group})"
}

create_user alice alice@zero-trust.lab Alice Admin alice admin
create_user bob bob@zero-trust.lab Bob Developer bob developer
create_user charlie charlie@zero-trust.lab Charlie Contractor charlie contractor

echo "==> Creating OIDC client 'flask-app'..."
curl -s -o /dev/null -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/clients" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d '{
    "clientId": "flask-app",
    "secret": "flask-app-secret",
    "redirectUris": ["http://localhost:5000/*"],
    "webOrigins": ["http://localhost:5000"],
    "publicClient": false,
    "standardFlowEnabled": true,
    "directAccessGrantsEnabled": true,
    "attributes": {"pkce.code.challenge.method": "S256"}
  }'
echo "    Created client: flask-app"

echo "==> Creating OIDC client 'oauth2-proxy'..."
curl -s -o /dev/null -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/clients" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d '{
    "clientId": "oauth2-proxy",
    "secret": "oauth2-proxy-secret",
    "redirectUris": ["http://localhost:4180/*"],
    "webOrigins": ["http://localhost:4180"],
    "publicClient": false,
    "standardFlowEnabled": true,
    "directAccessGrantsEnabled": true
  }'
echo "    Created client: oauth2-proxy"

echo ""
echo "==> Realm setup complete!"
echo "    Keycloak Console: ${KEYCLOAK_URL}/admin/master/console/#/${REALM}"
