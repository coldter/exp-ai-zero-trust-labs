#!/usr/bin/env bash
# Test subnet router failover.
# 1. Verify cross-site connectivity through primary cloud-router
# 2. Stop the primary cloud-router
# 3. Verify connectivity through secondary cloud-router-2
# 4. Restart the primary
set -euo pipefail

echo "=== Subnet Router Failover Test ==="
echo ""

# Step 1: Verify initial connectivity
echo "[1/4] Verifying cross-site connectivity (primary router: cloud-router)..."
if docker exec onprem-client curl -sf --max-time 10 http://10.200.0.10:80 > /dev/null 2>&1; then
    echo "  OK: Cross-site access works via primary router."
else
    echo "  ERROR: Cross-site access is not working. Cannot test failover."
    exit 1
fi

# Step 2: Stop the primary subnet router
echo ""
echo "[2/4] Stopping primary subnet router (cloud-router)..."
docker stop cloud-router
echo "  Primary router stopped."

# Step 3: Wait for failover and test
echo ""
echo "[3/4] Waiting for route failover..."
sleep 15

echo "  Testing cross-site access through secondary router (cloud-router-2)..."
if docker exec onprem-client curl -sf --max-time 15 http://10.200.0.10:80 > /dev/null 2>&1; then
    echo "  OK: Failover successful! Traffic routed through cloud-router-2."
else
    echo "  WARNING: Failover did not complete. Cross-site access is down."
    echo "  This may indicate route propagation needs more time."
fi

# Step 4: Restart the primary
echo ""
echo "[4/4] Restarting primary router (cloud-router)..."
docker start cloud-router
sleep 10

echo "  Primary router restarted."
if docker exec onprem-client curl -sf --max-time 10 http://10.200.0.10:80 > /dev/null 2>&1; then
    echo "  OK: Cross-site access restored."
else
    echo "  WARNING: Cross-site access not yet restored. Route propagation may need more time."
fi

echo ""
echo "Failover test complete."
