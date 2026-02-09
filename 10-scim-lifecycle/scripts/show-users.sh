#!/usr/bin/env bash
# show-users.sh - Display users in both Keycloak and the target application
#
# Shows a side-by-side comparison to verify sync status.

set -euo pipefail

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
SCIM_TOKEN="${SCIM_TOKEN:-scim-bridge-secret-token}"

echo "=========================================="
echo "  Users Comparison: Keycloak vs Target App"
echo "=========================================="
echo ""

# Get Keycloak admin token
TOKEN=$(curl -s -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=password&client_id=admin-cli&username=admin&password=admin" | jq -r '.access_token')

echo "--- Keycloak Users (source of truth) ---"
KC_USERS=$(curl -s "${KEYCLOAK_URL}/admin/realms/zero-trust/users" \
  -H "Authorization: Bearer ${TOKEN}")

echo "${KC_USERS}" | jq -r '.[] | "  \(.username)\t\(.email // "N/A")\t\(if .enabled then "active" else "disabled" end)"' | \
  column -t -s $'\t' 2>/dev/null || echo "${KC_USERS}" | jq -r '.[] | "  \(.username) | \(.email // "N/A") | \(if .enabled then "active" else "disabled" end)"'

echo ""
echo "--- Target App Users (SCIM endpoint) ---"
TARGET_USERS=$(curl -s http://localhost:8001/scim/v2/Users \
  -H "Authorization: Bearer ${SCIM_TOKEN}")

echo "${TARGET_USERS}" | jq -r '.Resources[] | "  \(.userName)\t\(.emails[0].value // "N/A")\t\(if .active then "active" else "disabled" end)"' | \
  column -t -s $'\t' 2>/dev/null || echo "${TARGET_USERS}" | jq -r '.Resources[] | "  \(.userName) | \(.emails[0].value // "N/A") | \(if .active then "active" else "disabled" end)"'

echo ""
echo "--- Groups in Target App ---"
GROUPS=$(curl -s http://localhost:8001/scim/v2/Groups \
  -H "Authorization: Bearer ${SCIM_TOKEN}")
echo "${GROUPS}" | jq -r '.Resources[] | "  \(.displayName): \([.members[].display] | join(", "))"'

echo ""
echo "--- Sync Status ---"
curl -s http://localhost:8000/api/status | jq '{last_sync, users_mapped, groups_mapped}'
