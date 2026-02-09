#!/bin/sh
# show-svids.sh -- Display current SVIDs issued to workloads
#
# This script queries the SPIRE server to show all registered entries
# and currently attested agents. It helps visualize the identity state
# of the system.

set -e

SERVER_SOCK="/opt/spire/shared/spire-server.sock"
SPIRE_CMD="/opt/spire/bin/spire-server"

echo "============================================"
echo "  SPIRE Identity Overview"
echo "============================================"
echo ""

echo "--- Trust Domain ---"
echo "  spiffe://example.org"
echo ""

echo "--- Attested Agents ---"
$SPIRE_CMD agent list -socketPath "$SERVER_SOCK" 2>/dev/null || echo "  (no agents)"
echo ""

echo "--- Registered Workload Entries ---"
$SPIRE_CMD entry show -socketPath "$SERVER_SOCK" 2>/dev/null || echo "  (no entries)"
echo ""

echo "============================================"
