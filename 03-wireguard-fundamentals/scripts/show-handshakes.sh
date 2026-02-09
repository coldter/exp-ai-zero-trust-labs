#!/usr/bin/env bash
# Display WireGuard handshake status for all peers.
set -euo pipefail

echo "=== WireGuard Handshake Status ==="
for peer in peer-a peer-b peer-c hub; do
    echo ""
    echo "--- $peer ---"
    if docker exec "$peer" wg show wg0 latest-handshakes 2>/dev/null; then
        :
    else
        echo "  (no handshakes or interface not up)"
    fi
done
