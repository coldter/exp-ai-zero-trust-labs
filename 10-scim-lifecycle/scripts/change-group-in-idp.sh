#!/usr/bin/env bash
# change-group-in-idp.sh - Add or remove a user from a group in Keycloak
#
# Usage: change-group-in-idp.sh <username> <group> <add|remove>
#
# Examples:
#   change-group-in-idp.sh bob admin add
#   change-group-in-idp.sh charlie contractor remove

set -euo pipefail

USERNAME="${1:?Usage: $0 <username> <group> <add|remove>}"
GROUP="${2:?Usage: $0 <username> <group> <add|remove>}"
ACTION="${3:?Usage: $0 <username> <group> <add|remove>}"

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
REALM="zero-trust"

echo "==> ${ACTION^} user '${USERNAME}' ${ACTION} group '${GROUP}'..."

# Get admin token
TOKEN=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password&client_id=admin-cli&username=admin&password=admin" | jq -r '.access_token')

AUTH="Authorization: Bearer ${TOKEN}"

# Get user ID
USER_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${USERNAME}" \
  -H "${AUTH}" | jq -r '.[0].id')

# Get group ID
GROUP_ID=$(curl -s "${KEYCLOAK_URL}/admin/realms/${REALM}/groups?search=${GROUP}" \
  -H "${AUTH}" | jq -r '.[0].id')

if [ -z "${USER_ID}" ] || [ "${USER_ID}" = "null" ]; then
  echo "ERROR: User '${USERNAME}' not found."
  exit 1
fi

if [ -z "${GROUP_ID}" ] || [ "${GROUP_ID}" = "null" ]; then
  echo "ERROR: Group '${GROUP}' not found."
  exit 1
fi

case "${ACTION}" in
  add)
    curl -s -o /dev/null -X PUT "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${USER_ID}/groups/${GROUP_ID}" \
      -H "${AUTH}"
    echo "    User '${USERNAME}' added to group '${GROUP}'."
    ;;
  remove)
    curl -s -o /dev/null -X DELETE "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${USER_ID}/groups/${GROUP_ID}" \
      -H "${AUTH}"
    echo "    User '${USERNAME}' removed from group '${GROUP}'."
    ;;
  *)
    echo "ERROR: Action must be 'add' or 'remove'"
    exit 1
    ;;
esac

echo "    Trigger a sync to propagate: make sync"
