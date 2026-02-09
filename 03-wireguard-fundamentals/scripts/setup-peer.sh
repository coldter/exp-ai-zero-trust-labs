#!/usr/bin/env bash
# Set up WireGuard interface inside a container.
# Called as the container entrypoint: setup-peer.sh <peer-name>
set -euo pipefail

PEER_NAME="${1:?Usage: setup-peer.sh <peer-name>}"
CONF="/etc/wireguard/wg0.conf"

echo "[setup] Configuring WireGuard for $PEER_NAME..."

if [ ! -f "$CONF" ]; then
    echo "[setup] WARNING: No wg0.conf found for $PEER_NAME. Skipping WireGuard setup."
    exit 0
fi

# Bring up the WireGuard interface using wg-quick
# wg-quick handles: creating the interface, setting address, adding routes,
# configuring peers, and (optionally) DNS.
wg-quick up wg0

echo "[setup] WireGuard interface wg0 is up for $PEER_NAME"
wg show wg0
echo "[setup] Done."
