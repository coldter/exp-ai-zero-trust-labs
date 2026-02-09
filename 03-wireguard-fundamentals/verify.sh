#!/usr/bin/env bash
# verify.sh -- Automated verification for Lab 03: WireGuard Mesh Network
# Checks that WireGuard tunnels are up and peers can communicate.
set -euo pipefail

PASS=0
FAIL=0
TOPOLOGY=$(cat "$(dirname "$0")/configs/.active-topology" 2>/dev/null || echo "full-mesh")

pass() { echo "  PASS: $1"; ((PASS++)); }
fail() { echo "  FAIL: $1"; ((FAIL++)); }

check_container() {
    local name="$1"
    if docker inspect "$name" --format '{{.State.Running}}' 2>/dev/null | grep -q true; then
        pass "Container $name is running"
    else
        fail "Container $name is not running"
    fi
}

check_wg_interface() {
    local name="$1"
    if docker exec "$name" wg show wg0 2>/dev/null | grep -q "interface"; then
        pass "$name has wg0 interface up"
    else
        fail "$name wg0 interface is not up"
    fi
}

check_ping() {
    local from="$1" to_ip="$2" to_name="$3"
    if docker exec "$from" ping -c 2 -W 5 "$to_ip" > /dev/null 2>&1; then
        pass "$from can ping $to_name ($to_ip)"
    else
        fail "$from cannot ping $to_name ($to_ip)"
    fi
}

check_handshake() {
    local name="$1"
    if docker exec "$name" wg show wg0 latest-handshakes 2>/dev/null | grep -qv "^$"; then
        pass "$name has active handshakes"
    else
        fail "$name has no active handshakes"
    fi
}

echo "============================================"
echo " Lab 03: WireGuard Mesh Network Verification"
echo " Topology: $TOPOLOGY"
echo "============================================"
echo ""

# 1. Check containers are running
echo "[1/4] Checking containers..."
check_container peer-a
check_container peer-b
check_container peer-c
check_container hub

# 2. Check WireGuard interfaces
echo ""
echo "[2/4] Checking WireGuard interfaces..."
check_wg_interface peer-a
check_wg_interface peer-b
if [ "$TOPOLOGY" != "point-to-point" ]; then
    check_wg_interface peer-c
    check_wg_interface hub
fi

# 3. Check connectivity
echo ""
echo "[3/4] Checking tunnel connectivity..."
case "$TOPOLOGY" in
    point-to-point)
        check_ping peer-a 10.0.0.2 peer-b
        check_ping peer-b 10.0.0.1 peer-a
        ;;
    full-mesh)
        check_ping peer-a 10.0.0.2 peer-b
        check_ping peer-a 10.0.0.3 peer-c
        check_ping peer-a 10.0.0.4 hub
        check_ping peer-b 10.0.0.3 peer-c
        check_ping peer-c 10.0.0.4 hub
        ;;
    hub-spoke)
        check_ping peer-a 10.0.0.4 hub
        check_ping peer-b 10.0.0.4 hub
        check_ping peer-c 10.0.0.4 hub
        # spoke-to-spoke through hub
        check_ping peer-a 10.0.0.2 "peer-b (via hub)"
        ;;
esac

# 4. Check handshakes
echo ""
echo "[4/4] Checking WireGuard handshakes..."
check_handshake peer-a
check_handshake peer-b

echo ""
echo "============================================"
echo " Results: $PASS passed, $FAIL failed"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "Some checks failed. Run 'make show-mesh' for diagnostics."
    exit 1
else
    echo ""
    echo "All checks passed! WireGuard mesh is working."
    exit 0
fi
