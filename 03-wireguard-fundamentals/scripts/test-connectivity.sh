#!/usr/bin/env bash
# Test connectivity between WireGuard peers.
# Runs inside a container or from the host via docker exec.
set -euo pipefail

TOPOLOGY="${1:-full-mesh}"
PASS=0
FAIL=0

check_ping() {
    local from="$1" to_ip="$2" to_name="$3"
    if docker exec "$from" ping -c 2 -W 3 "$to_ip" > /dev/null 2>&1; then
        echo "  PASS: $from -> $to_name ($to_ip)"
        ((PASS++))
    else
        echo "  FAIL: $from -> $to_name ($to_ip)"
        ((FAIL++))
    fi
}

echo "=== Connectivity Test (topology: $TOPOLOGY) ==="

case "$TOPOLOGY" in
    point-to-point)
        echo "Testing point-to-point (peer-a <-> peer-b)..."
        check_ping peer-a 10.0.0.2 peer-b
        check_ping peer-b 10.0.0.1 peer-a
        ;;
    full-mesh)
        echo "Testing full mesh (all peers)..."
        check_ping peer-a 10.0.0.2 peer-b
        check_ping peer-a 10.0.0.3 peer-c
        check_ping peer-a 10.0.0.4 hub
        check_ping peer-b 10.0.0.1 peer-a
        check_ping peer-b 10.0.0.3 peer-c
        check_ping peer-b 10.0.0.4 hub
        check_ping peer-c 10.0.0.1 peer-a
        check_ping peer-c 10.0.0.2 peer-b
        check_ping peer-c 10.0.0.4 hub
        check_ping hub 10.0.0.1 peer-a
        check_ping hub 10.0.0.2 peer-b
        check_ping hub 10.0.0.3 peer-c
        ;;
    hub-spoke)
        echo "Testing hub-and-spoke..."
        # Spokes can reach hub
        check_ping peer-a 10.0.0.4 hub
        check_ping peer-b 10.0.0.4 hub
        check_ping peer-c 10.0.0.4 hub
        # Spokes can reach each other through hub
        check_ping peer-a 10.0.0.2 peer-b
        check_ping peer-a 10.0.0.3 peer-c
        check_ping peer-b 10.0.0.1 peer-a
        ;;
esac

echo ""
echo "Results: $PASS passed, $FAIL failed"

if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
