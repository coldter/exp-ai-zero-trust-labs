#!/usr/bin/env bash
# Initialize the hybrid cloud network.
# Creates Headscale user, generates auth keys, registers all nodes,
# sets up subnet routes, and configures split DNS.
set -euo pipefail

HEADSCALE="headscale"
USER="lab-user"
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "======================================"
echo " Initializing Hybrid Cloud Bridge"
echo "======================================"

# --- Wait for Headscale ---
echo "[init] Waiting for Headscale..."
for i in $(seq 1 30); do
    if docker exec "$HEADSCALE" headscale nodes list >/dev/null 2>&1; then
        break
    fi
    sleep 2
done

# --- Create user ---
echo "[init] Creating Headscale user..."
docker exec "$HEADSCALE" headscale users create "$USER" 2>/dev/null || true

# --- Generate auth keys ---
echo "[init] Generating auth keys for all nodes..."

gen_key() {
    docker exec "$HEADSCALE" headscale preauthkeys create \
        --user "$USER" --reusable --expiration 24h 2>/dev/null | tail -1
}

KEY_ONPREM_CLIENT=$(gen_key)
KEY_ONPREM_ROUTER=$(gen_key)
KEY_CLOUD_CLIENT=$(gen_key)
KEY_CLOUD_ROUTER=$(gen_key)
KEY_CLOUD_ROUTER2=$(gen_key)

# --- Register nodes ---
echo "[init] Registering on-prem nodes..."

docker exec onprem-client tailscale up \
    --login-server=http://172.30.0.10:8080 \
    --authkey="$KEY_ONPREM_CLIENT" \
    --hostname=onprem-client 2>/dev/null &

docker exec onprem-router tailscale up \
    --login-server=http://172.30.0.10:8080 \
    --authkey="$KEY_ONPREM_ROUTER" \
    --hostname=onprem-router \
    --advertise-routes=10.100.0.0/24 2>/dev/null &

echo "[init] Registering cloud nodes..."

docker exec cloud-client tailscale up \
    --login-server=http://172.30.0.10:8080 \
    --authkey="$KEY_CLOUD_CLIENT" \
    --hostname=cloud-client 2>/dev/null &

docker exec cloud-router tailscale up \
    --login-server=http://172.30.0.10:8080 \
    --authkey="$KEY_CLOUD_ROUTER" \
    --hostname=cloud-router \
    --advertise-routes=10.200.0.0/24 2>/dev/null &

docker exec cloud-router-2 tailscale up \
    --login-server=http://172.30.0.10:8080 \
    --authkey="$KEY_CLOUD_ROUTER2" \
    --hostname=cloud-router-2 \
    --advertise-routes=10.200.0.0/24 2>/dev/null &

# Wait for all registrations
wait
sleep 5

# --- Approve subnet routes ---
echo "[init] Approving subnet routes..."

approve_routes() {
    local node_name="$1"
    local node_id
    node_id=$(docker exec "$HEADSCALE" headscale nodes list -o json 2>/dev/null \
        | jq -r ".[] | select(.given_name==\"$node_name\" or .name==\"$node_name\") | .id" \
        | head -1)

    if [ -n "$node_id" ] && [ "$node_id" != "null" ]; then
        for route_id in $(docker exec "$HEADSCALE" headscale routes list --identifier "$node_id" -o json 2>/dev/null \
            | jq -r '.[].id' 2>/dev/null); do
            docker exec "$HEADSCALE" headscale routes enable --route "$route_id" 2>/dev/null || true
        done
        echo "[init] Routes approved for $node_name (node $node_id)"
    else
        echo "[init] WARNING: Could not find node $node_name"
    fi
}

approve_routes "onprem-router"
approve_routes "cloud-router"
approve_routes "cloud-router-2"

# --- Summary ---
echo ""
echo "[init] Initialization complete."
echo ""
echo "Registered nodes:"
docker exec "$HEADSCALE" headscale nodes list 2>/dev/null
echo ""
echo "Routes:"
docker exec "$HEADSCALE" headscale routes list 2>/dev/null || true
