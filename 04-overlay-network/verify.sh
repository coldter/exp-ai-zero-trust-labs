#!/usr/bin/env bash
# verify.sh -- Automated verification for Lab 04: Overlay Network with Headscale
set -euo pipefail

PASS=0
FAIL=0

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

echo "============================================"
echo " Lab 04: Overlay Network Verification"
echo "============================================"
echo ""

# 1. Check containers
echo "[1/5] Checking containers..."
check_container headscale
check_container client-1
check_container client-2
check_container client-3
check_container subnet-router
check_container web-app

# 2. Check Headscale is responding
echo ""
echo "[2/5] Checking Headscale server..."
if docker exec headscale headscale nodes list > /dev/null 2>&1; then
    pass "Headscale is responding"
else
    fail "Headscale is not responding"
fi

# 3. Check node registration
echo ""
echo "[3/5] Checking node registration..."
NODE_COUNT=$(docker exec headscale headscale nodes list -o json 2>/dev/null | jq length 2>/dev/null || echo 0)
if [ "$NODE_COUNT" -ge 3 ]; then
    pass "$NODE_COUNT nodes registered with Headscale"
else
    fail "Only $NODE_COUNT nodes registered (expected >= 3)"
fi

# 4. Check Tailscale status on clients
echo ""
echo "[4/5] Checking Tailscale status on clients..."
for client in client-1 client-2 client-3; do
    if docker exec "$client" tailscale status > /dev/null 2>&1; then
        pass "$client has active Tailscale connection"
    else
        fail "$client Tailscale is not connected"
    fi
done

# 5. Check overlay connectivity
echo ""
echo "[5/5] Checking overlay connectivity..."
if docker exec client-1 tailscale ping --timeout 10s client-2 > /dev/null 2>&1; then
    pass "client-1 can ping client-2 via overlay"
else
    fail "client-1 cannot ping client-2 via overlay"
fi

if docker exec client-1 tailscale ping --timeout 10s client-3 > /dev/null 2>&1; then
    pass "client-1 can ping client-3 via overlay"
else
    fail "client-1 cannot ping client-3 via overlay"
fi

# Check private network access through subnet router
if docker exec client-1 curl -sf --max-time 10 http://192.168.50.10:80 > /dev/null 2>&1; then
    pass "client-1 can reach private web-app via subnet router"
else
    fail "client-1 cannot reach private web-app (subnet routing may not be approved)"
fi

echo ""
echo "============================================"
echo " Results: $PASS passed, $FAIL failed"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "Some checks failed. Debug with:"
    echo "  docker exec headscale headscale nodes list"
    echo "  docker exec client-1 tailscale status"
    echo "  make logs"
    exit 1
else
    echo ""
    echo "All checks passed! Overlay network is working."
    exit 0
fi
