#!/usr/bin/env bash
# verify.sh -- Automated verification for Lab 14: Hybrid Cloud Bridge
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
echo " Lab 14: Hybrid Cloud Bridge Verification"
echo "============================================"
echo ""

# 1. Check all containers
echo "[1/6] Checking containers..."
for c in headscale onprem-app onprem-client onprem-router coredns cloud-app cloud-client cloud-router cloud-router-2; do
    check_container "$c"
done

# 2. Check Headscale
echo ""
echo "[2/6] Checking Headscale coordination server..."
if docker exec headscale headscale nodes list > /dev/null 2>&1; then
    pass "Headscale is responding"
else
    fail "Headscale is not responding"
fi

NODE_COUNT=$(docker exec headscale headscale nodes list -o json 2>/dev/null | jq length 2>/dev/null || echo 0)
if [ "$NODE_COUNT" -ge 4 ]; then
    pass "$NODE_COUNT nodes registered (expected >= 4)"
else
    fail "Only $NODE_COUNT nodes registered (expected >= 4)"
fi

# 3. Check overlay connectivity
echo ""
echo "[3/6] Checking overlay connectivity..."
if docker exec onprem-client tailscale ping --timeout 10s cloud-client > /dev/null 2>&1; then
    pass "onprem-client can reach cloud-client via overlay"
else
    fail "onprem-client cannot reach cloud-client via overlay"
fi

# 4. Check cross-site connectivity via subnet routers
echo ""
echo "[4/6] Checking cross-site connectivity..."
if docker exec onprem-client curl -sf --max-time 10 http://10.200.0.10:80 > /dev/null 2>&1; then
    pass "onprem-client can reach cloud-app via subnet router"
else
    fail "onprem-client cannot reach cloud-app via subnet router"
fi

if docker exec cloud-client curl -sf --max-time 10 http://10.100.0.10:80 > /dev/null 2>&1; then
    pass "cloud-client can reach onprem-app via subnet router"
else
    fail "cloud-client cannot reach onprem-app via subnet router"
fi

# 5. Check split DNS
echo ""
echo "[5/6] Checking split DNS..."
if docker exec onprem-client dig +short @10.100.0.53 cloud-app.cloud.internal 2>/dev/null | grep -q "10.200.0.10"; then
    pass "cloud-app.cloud.internal resolves correctly"
else
    fail "cloud-app.cloud.internal DNS resolution failed"
fi

if docker exec onprem-client dig +short @10.100.0.53 onprem-app.onprem.internal 2>/dev/null | grep -q "10.100.0.10"; then
    pass "onprem-app.onprem.internal resolves correctly"
else
    fail "onprem-app.onprem.internal DNS resolution failed"
fi

# 6. Check subnet routes are approved
echo ""
echo "[6/6] Checking subnet routes..."
ROUTE_COUNT=$(docker exec headscale headscale routes list -o json 2>/dev/null | jq '[.[] | select(.enabled==true)] | length' 2>/dev/null || echo 0)
if [ "$ROUTE_COUNT" -ge 2 ]; then
    pass "$ROUTE_COUNT subnet routes enabled (expected >= 2)"
else
    fail "Only $ROUTE_COUNT enabled routes (expected >= 2)"
fi

echo ""
echo "============================================"
echo " Results: $PASS passed, $FAIL failed"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "Some checks failed. Debug with:"
    echo "  make show-network"
    echo "  make logs"
    exit 1
else
    echo ""
    echo "All checks passed! Hybrid cloud bridge is working."
    exit 0
fi
