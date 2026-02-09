#!/usr/bin/env bash
# Apply an ACL policy file to Headscale.
# Usage: apply-acl.sh <policy-name>
# Policy names: allow-all, default-deny, group-based, tag-based
set -euo pipefail

POLICY="${1:?Usage: apply-acl.sh <allow-all|default-deny|group-based|tag-based>}"
HEADSCALE_CONTAINER="headscale"
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
POLICY_FILE="$BASE_DIR/configs/acl-policies/${POLICY}.json"

if [ ! -f "$POLICY_FILE" ]; then
    echo "ERROR: Policy file not found: $POLICY_FILE"
    echo "Available policies:"
    ls "$BASE_DIR/configs/acl-policies/"
    exit 1
fi

echo "[acl] Applying ACL policy: $POLICY"

# Strip comments from JSON (Headscale's HuJSON parser handles this,
# but we copy the file to the container's expected location)
docker cp "$POLICY_FILE" "$HEADSCALE_CONTAINER:/etc/headscale/acl-policy.json"

# Update Headscale config to point to the policy file
# We do this by restarting with the policy path set
docker exec "$HEADSCALE_CONTAINER" sh -c \
    'sed -i "s|path: .*|path: /etc/headscale/acl-policy.json|" /etc/headscale/config.yaml 2>/dev/null || true'

# Force Headscale to reload the policy
# Headscale reads the ACL file on startup and watches for changes
docker restart "$HEADSCALE_CONTAINER"

echo "[acl] Waiting for Headscale to restart..."
sleep 5

echo "[acl] Policy '$POLICY' applied."
echo "[acl] Test with: make test-acl"
