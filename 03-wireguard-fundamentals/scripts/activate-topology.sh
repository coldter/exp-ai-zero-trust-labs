#!/usr/bin/env bash
# Activate a topology by generating WireGuard configs from keys.
# Usage: activate-topology.sh <point-to-point|full-mesh|hub-spoke>
set -euo pipefail

TOPOLOGY="${1:-full-mesh}"
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
KEYS_DIR="$BASE_DIR/configs/keys"
ACTIVE_DIR="$BASE_DIR/configs/active"
TEMPLATE_DIR="$BASE_DIR/configs/$TOPOLOGY"

# Ensure keys exist
if [ ! -f "$KEYS_DIR/peer-a.key" ]; then
    echo "[activate] Keys not found. Run 'make gen-keys' first."
    exit 1
fi

# Read keys into variables
PEER_A_KEY=$(cat "$KEYS_DIR/peer-a.key")
PEER_A_PUB=$(cat "$KEYS_DIR/peer-a.pub")
PEER_B_KEY=$(cat "$KEYS_DIR/peer-b.key")
PEER_B_PUB=$(cat "$KEYS_DIR/peer-b.pub")
PEER_C_KEY=$(cat "$KEYS_DIR/peer-c.key")
PEER_C_PUB=$(cat "$KEYS_DIR/peer-c.pub")
HUB_KEY=$(cat "$KEYS_DIR/hub.key")
HUB_PUB=$(cat "$KEYS_DIR/hub.pub")

# Clean active directory
rm -rf "$ACTIVE_DIR"
mkdir -p "$ACTIVE_DIR"/{peer-a,peer-b,peer-c,hub}

generate_p2p() {
    # Point-to-point: only peer-a <-> peer-b
    cat > "$ACTIVE_DIR/peer-a/wg0.conf" <<EOF
# WireGuard config for peer-a (point-to-point topology)
[Interface]
PrivateKey = $PEER_A_KEY
Address = 10.0.0.1/24
ListenPort = 51820

# Peer B -- direct tunnel partner
[Peer]
PublicKey = $PEER_B_PUB
AllowedIPs = 10.0.0.2/32
Endpoint = 172.20.0.11:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/peer-b/wg0.conf" <<EOF
# WireGuard config for peer-b (point-to-point topology)
[Interface]
PrivateKey = $PEER_B_KEY
Address = 10.0.0.2/24
ListenPort = 51820

# Peer A -- direct tunnel partner
[Peer]
PublicKey = $PEER_A_PUB
AllowedIPs = 10.0.0.1/32
Endpoint = 172.20.0.10:51820
PersistentKeepalive = 25
EOF

    # peer-c and hub get empty configs (not part of p2p)
    cat > "$ACTIVE_DIR/peer-c/wg0.conf" <<EOF
# WireGuard config for peer-c (not active in point-to-point topology)
[Interface]
PrivateKey = $PEER_C_KEY
Address = 10.0.0.3/24
ListenPort = 51820
EOF

    cat > "$ACTIVE_DIR/hub/wg0.conf" <<EOF
# WireGuard config for hub (not active in point-to-point topology)
[Interface]
PrivateKey = $HUB_KEY
Address = 10.0.0.4/24
ListenPort = 51820
EOF
}

generate_full_mesh() {
    # Full mesh: every peer connects to every other peer
    cat > "$ACTIVE_DIR/peer-a/wg0.conf" <<EOF
# WireGuard config for peer-a (full-mesh topology)
[Interface]
PrivateKey = $PEER_A_KEY
Address = 10.0.0.1/24
ListenPort = 51820

[Peer]
PublicKey = $PEER_B_PUB
AllowedIPs = 10.0.0.2/32
Endpoint = 172.20.0.11:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $PEER_C_PUB
AllowedIPs = 10.0.0.3/32
Endpoint = 172.20.0.12:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $HUB_PUB
AllowedIPs = 10.0.0.4/32
Endpoint = 172.20.0.13:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/peer-b/wg0.conf" <<EOF
# WireGuard config for peer-b (full-mesh topology)
[Interface]
PrivateKey = $PEER_B_KEY
Address = 10.0.0.2/24
ListenPort = 51820

[Peer]
PublicKey = $PEER_A_PUB
AllowedIPs = 10.0.0.1/32
Endpoint = 172.20.0.10:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $PEER_C_PUB
AllowedIPs = 10.0.0.3/32
Endpoint = 172.20.0.12:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $HUB_PUB
AllowedIPs = 10.0.0.4/32
Endpoint = 172.20.0.13:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/peer-c/wg0.conf" <<EOF
# WireGuard config for peer-c (full-mesh topology)
[Interface]
PrivateKey = $PEER_C_KEY
Address = 10.0.0.3/24
ListenPort = 51820

[Peer]
PublicKey = $PEER_A_PUB
AllowedIPs = 10.0.0.1/32
Endpoint = 172.20.0.10:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $PEER_B_PUB
AllowedIPs = 10.0.0.2/32
Endpoint = 172.20.0.11:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $HUB_PUB
AllowedIPs = 10.0.0.4/32
Endpoint = 172.20.0.13:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/hub/wg0.conf" <<EOF
# WireGuard config for hub (full-mesh topology)
[Interface]
PrivateKey = $HUB_KEY
Address = 10.0.0.4/24
ListenPort = 51820

[Peer]
PublicKey = $PEER_A_PUB
AllowedIPs = 10.0.0.1/32
Endpoint = 172.20.0.10:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $PEER_B_PUB
AllowedIPs = 10.0.0.2/32
Endpoint = 172.20.0.11:51820
PersistentKeepalive = 25

[Peer]
PublicKey = $PEER_C_PUB
AllowedIPs = 10.0.0.3/32
Endpoint = 172.20.0.12:51820
PersistentKeepalive = 25
EOF
}

generate_hub_spoke() {
    # Hub-and-spoke: spokes connect only to hub, hub forwards between them.
    # The hub has AllowedIPs = 10.0.0.0/24 effectively, and spokes route
    # everything through the hub.
    cat > "$ACTIVE_DIR/peer-a/wg0.conf" <<EOF
# WireGuard config for peer-a (hub-and-spoke topology)
# All traffic to other peers routes through the hub.
[Interface]
PrivateKey = $PEER_A_KEY
Address = 10.0.0.1/24
ListenPort = 51820

# Hub -- all traffic goes here
[Peer]
PublicKey = $HUB_PUB
AllowedIPs = 10.0.0.0/24
Endpoint = 172.20.0.13:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/peer-b/wg0.conf" <<EOF
# WireGuard config for peer-b (hub-and-spoke topology)
[Interface]
PrivateKey = $PEER_B_KEY
Address = 10.0.0.2/24
ListenPort = 51820

# Hub -- all traffic goes here
[Peer]
PublicKey = $HUB_PUB
AllowedIPs = 10.0.0.0/24
Endpoint = 172.20.0.13:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/peer-c/wg0.conf" <<EOF
# WireGuard config for peer-c (hub-and-spoke topology)
[Interface]
PrivateKey = $PEER_C_KEY
Address = 10.0.0.3/24
ListenPort = 51820

# Hub -- all traffic goes here
[Peer]
PublicKey = $HUB_PUB
AllowedIPs = 10.0.0.0/24
Endpoint = 172.20.0.13:51820
PersistentKeepalive = 25
EOF

    cat > "$ACTIVE_DIR/hub/wg0.conf" <<EOF
# WireGuard config for hub (hub-and-spoke topology)
# The hub accepts connections from all spokes and forwards between them.
# IP forwarding (sysctl net.ipv4.ip_forward=1) must be enabled.
[Interface]
PrivateKey = $HUB_KEY
Address = 10.0.0.4/24
ListenPort = 51820

# Spoke: peer-a
[Peer]
PublicKey = $PEER_A_PUB
AllowedIPs = 10.0.0.1/32
Endpoint = 172.20.0.10:51820
PersistentKeepalive = 25

# Spoke: peer-b
[Peer]
PublicKey = $PEER_B_PUB
AllowedIPs = 10.0.0.2/32
Endpoint = 172.20.0.11:51820
PersistentKeepalive = 25

# Spoke: peer-c
[Peer]
PublicKey = $PEER_C_PUB
AllowedIPs = 10.0.0.3/32
Endpoint = 172.20.0.12:51820
PersistentKeepalive = 25
EOF
}

case "$TOPOLOGY" in
    point-to-point|p2p)
        echo "[activate] Generating point-to-point configs..."
        generate_p2p
        ;;
    full-mesh|full)
        echo "[activate] Generating full-mesh configs..."
        generate_full_mesh
        ;;
    hub-spoke|hub)
        echo "[activate] Generating hub-and-spoke configs..."
        generate_hub_spoke
        ;;
    *)
        echo "ERROR: Unknown topology '$TOPOLOGY'"
        echo "Usage: $0 <point-to-point|full-mesh|hub-spoke>"
        exit 1
        ;;
esac

echo "[activate] Configs written to $ACTIVE_DIR"
