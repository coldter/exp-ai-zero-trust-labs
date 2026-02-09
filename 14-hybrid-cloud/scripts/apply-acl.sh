#!/usr/bin/env bash
# Apply the cross-site ACL policy to Headscale.
set -euo pipefail

HEADSCALE="headscale"
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
POLICY_FILE="$BASE_DIR/configs/acl-policies/cross-site.json"

if [ ! -f "$POLICY_FILE" ]; then
    echo "ERROR: Policy file not found: $POLICY_FILE"
    exit 1
fi

echo "[acl] Applying cross-site ACL policy..."

docker cp "$POLICY_FILE" "$HEADSCALE:/etc/headscale/acl-policy.json"

docker exec "$HEADSCALE" sh -c \
    'sed -i "s|path: .*|path: /etc/headscale/acl-policy.json|" /etc/headscale/config.yaml 2>/dev/null || true'

docker restart "$HEADSCALE"

echo "[acl] Waiting for Headscale to restart..."
sleep 5

echo "[acl] Cross-site ACL policy applied."
