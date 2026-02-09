#!/usr/bin/env bash
# Register Tailscale nodes with Headscale.
# Nodes use their TS_AUTHKEY environment variable to authenticate.
# This script performs registration from inside each client container.
set -euo pipefail

HEADSCALE_CONTAINER="headscale"
USER="lab-user"
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Source the .env file if it exists
if [ -f "$BASE_DIR/.env" ]; then
    set -a
    source "$BASE_DIR/.env"
    set +a
fi

echo "[register] Registering nodes with Headscale..."

register_node() {
    local container="$1"
    local authkey_var="$2"
    local extra_args="${3:-}"

    local authkey="${!authkey_var:-}"
    if [ -z "$authkey" ]; then
        echo "[register] WARNING: No auth key for $container ($authkey_var). Skipping."
        return
    fi

    echo "[register] Registering $container..."
    docker exec "$container" tailscale up \
        --login-server=http://172.30.0.10:8080 \
        --authkey="$authkey" \
        --hostname="$container" \
        $extra_args 2>/dev/null || echo "[register] $container may already be registered."
}

register_node "client-1" "TS_AUTHKEY_CLIENT1"
register_node "client-2" "TS_AUTHKEY_CLIENT2"
register_node "client-3" "TS_AUTHKEY_CLIENT3"
register_node "subnet-router" "TS_AUTHKEY_SUBROUTER" "--advertise-routes=192.168.50.0/24"

# Approve the subnet routes
echo "[register] Approving subnet routes..."
sleep 3

# Get subnet-router node ID and approve routes
ROUTER_ID=$(docker exec "$HEADSCALE_CONTAINER" headscale nodes list -o json 2>/dev/null \
    | jq -r '.[] | select(.given_name=="subnet-router" or .name=="subnet-router") | .id' \
    | head -1)

if [ -n "$ROUTER_ID" ]; then
    docker exec "$HEADSCALE_CONTAINER" headscale routes list --identifier "$ROUTER_ID" 2>/dev/null || true
    # Approve all routes for the subnet router
    for route_id in $(docker exec "$HEADSCALE_CONTAINER" headscale routes list --identifier "$ROUTER_ID" -o json 2>/dev/null \
        | jq -r '.[].id' 2>/dev/null); do
        docker exec "$HEADSCALE_CONTAINER" headscale routes enable --route "$route_id" 2>/dev/null || true
    done
    echo "[register] Subnet routes approved."
else
    echo "[register] WARNING: Could not find subnet-router node ID. Routes may need manual approval."
fi

echo "[register] Node list:"
docker exec "$HEADSCALE_CONTAINER" headscale nodes list 2>/dev/null

echo "[register] Registration complete."
