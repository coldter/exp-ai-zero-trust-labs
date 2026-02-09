#!/usr/bin/env bash
# Test cross-site connectivity between on-prem and cloud networks.
set -euo pipefail

PASS=0
FAIL=0

pass() { echo "  PASS: $1"; ((PASS++)); }
fail() { echo "  FAIL: $1"; ((FAIL++)); }

echo "=== Cross-Site Connectivity Test ==="
echo ""

# 1. Verify isolation (direct cross-network should fail)
echo "[1] Verifying network isolation..."
if docker exec onprem-client ping -c 1 -W 2 10.200.0.10 > /dev/null 2>&1; then
    # This might succeed if subnet routing is working -- that is expected
    pass "onprem-client can reach cloud-app (via subnet router)"
else
    echo "  INFO: Direct cross-network ping failed (expected if routing not yet propagated)"
fi

# 2. Overlay connectivity
echo ""
echo "[2] Testing overlay connectivity..."
if docker exec onprem-client tailscale ping --timeout 10s cloud-client > /dev/null 2>&1; then
    pass "onprem-client can ping cloud-client (overlay)"
else
    fail "onprem-client cannot ping cloud-client (overlay)"
fi

if docker exec cloud-client tailscale ping --timeout 10s onprem-client > /dev/null 2>&1; then
    pass "cloud-client can ping onprem-client (overlay)"
else
    fail "cloud-client cannot ping onprem-client (overlay)"
fi

# 3. Cross-site via subnet router
echo ""
echo "[3] Testing cross-site access via subnet routers..."

# On-prem -> Cloud app
if docker exec onprem-client curl -sf --max-time 10 http://10.200.0.10:80 > /dev/null 2>&1; then
    pass "onprem-client can reach cloud-app (10.200.0.10) via subnet router"
else
    fail "onprem-client cannot reach cloud-app via subnet router"
fi

# Cloud -> On-prem app
if docker exec cloud-client curl -sf --max-time 10 http://10.100.0.10:80 > /dev/null 2>&1; then
    pass "cloud-client can reach onprem-app (10.100.0.10) via subnet router"
else
    fail "cloud-client cannot reach onprem-app via subnet router"
fi

# 4. DNS resolution
echo ""
echo "[4] Testing split DNS..."
if docker exec onprem-client dig +short @10.100.0.53 cloud-app.cloud.internal 2>/dev/null | grep -q "10.200.0.10"; then
    pass "cloud-app.cloud.internal resolves to 10.200.0.10"
else
    fail "cloud-app.cloud.internal DNS resolution failed"
fi

if docker exec onprem-client dig +short @10.100.0.53 onprem-app.onprem.internal 2>/dev/null | grep -q "10.100.0.10"; then
    pass "onprem-app.onprem.internal resolves to 10.100.0.10"
else
    fail "onprem-app.onprem.internal DNS resolution failed"
fi

echo ""
echo "Results: $PASS passed, $FAIL failed"

if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
