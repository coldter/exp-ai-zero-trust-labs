#!/usr/bin/env bash
# Initialize Headscale: create user and generate auth keys.
# This script runs once during `make up`.
set -euo pipefail

HEADSCALE_CONTAINER="headscale"
USER="lab-user"
ENV_FILE="$(cd "$(dirname "$0")/.." && pwd)/.env"

echo "[init-headscale] Waiting for Headscale to be ready..."
for i in $(seq 1 30); do
    if docker exec "$HEADSCALE_CONTAINER" headscale nodes list >/dev/null 2>&1; then
        break
    fi
    sleep 2
done

# Create user (ignore error if already exists)
echo "[init-headscale] Creating user '$USER'..."
docker exec "$HEADSCALE_CONTAINER" headscale users create "$USER" 2>/dev/null || true

# Generate pre-auth keys for each client
echo "[init-headscale] Generating auth keys..."

generate_key() {
    local name="$1"
    local key
    key=$(docker exec "$HEADSCALE_CONTAINER" headscale preauthkeys create \
        --user "$USER" \
        --reusable \
        --expiration 24h 2>/dev/null | tail -1)
    echo "$key"
}

KEY_CLIENT1=$(generate_key client-1)
KEY_CLIENT2=$(generate_key client-2)
KEY_CLIENT3=$(generate_key client-3)
KEY_SUBROUTER=$(generate_key subnet-router)

# Write keys to .env file for docker-compose
cat > "$ENV_FILE" <<EOF
TS_AUTHKEY_CLIENT1=$KEY_CLIENT1
TS_AUTHKEY_CLIENT2=$KEY_CLIENT2
TS_AUTHKEY_CLIENT3=$KEY_CLIENT3
TS_AUTHKEY_SUBROUTER=$KEY_SUBROUTER
EOF

echo "[init-headscale] Auth keys written to .env"
echo "[init-headscale] Initialization complete."
