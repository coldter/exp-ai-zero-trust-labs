#!/usr/bin/env bash
# trigger-sync.sh - Trigger a manual SCIM sync
#
# Usage: trigger-sync.sh

set -euo pipefail

BRIDGE_URL="${BRIDGE_URL:-http://localhost:8000}"

echo "==> Triggering SCIM sync..."
RESULT=$(curl -s -X POST "${BRIDGE_URL}/api/sync")

echo "${RESULT}" | jq .

STATUS=$(echo "${RESULT}" | jq -r '.status')
if [ "${STATUS}" = "success" ]; then
  echo "==> Sync completed successfully."
else
  echo "==> Sync status: ${STATUS}"
fi
