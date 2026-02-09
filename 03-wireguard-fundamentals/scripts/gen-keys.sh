#!/usr/bin/env bash
# Generate WireGuard keypairs for all peers.
# Keys are stored in configs/keys/ and are gitignored.
set -euo pipefail

KEYS_DIR="$(cd "$(dirname "$0")/.." && pwd)/configs/keys"

# Only generate if keys do not already exist
if [ -f "$KEYS_DIR/peer-a.key" ]; then
    echo "[gen-keys] Keys already exist in $KEYS_DIR -- skipping."
    exit 0
fi

mkdir -p "$KEYS_DIR"

PEERS="peer-a peer-b peer-c hub"

for peer in $PEERS; do
    # Generate private key
    wg genkey > "$KEYS_DIR/$peer.key"
    # Derive public key
    wg pubkey < "$KEYS_DIR/$peer.key" > "$KEYS_DIR/$peer.pub"
    # Generate preshared key (optional extra layer)
    wg genpsk > "$KEYS_DIR/$peer.psk" 2>/dev/null || true
    echo "[gen-keys] Generated keypair for $peer"
done

# Set restrictive permissions on private keys
chmod 600 "$KEYS_DIR"/*.key

echo "[gen-keys] All keys generated in $KEYS_DIR"
