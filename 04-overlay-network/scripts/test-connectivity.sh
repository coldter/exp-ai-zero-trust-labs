#!/usr/bin/env bash
# Test overlay connectivity between Tailscale nodes.
set -euo pipefail

PASS=0
FAIL=0

pass() { echo "  PASS: $1"; ((PASS++)); }
fail() { echo "  FAIL: $1"; ((FAIL++)); }

test_tailscale_ping() {
    local from="$1" to="$2"
    if docker exec "$from" tailscale ping --timeout 5s "$to" > /dev/null 2>&1; then
        pass "$from -> $to (overlay ping)"
    else
        fail "$from -> $to (overlay ping)"
    fi
}

test_http() {
    local from="$1" url="$2" desc="$3"
    if docker exec "$from" curl -sf --max-time 5 "$url" > /dev/null 2>&1; then
        pass "$from -> $desc (HTTP)"
    else
        fail "$from -> $desc (HTTP)"
    fi
}

echo "=== Overlay Connectivity Test ==="
echo ""

echo "[1] Tailscale ping between clients..."
test_tailscale_ping client-1 client-2
test_tailscale_ping client-1 client-3
test_tailscale_ping client-2 client-3

echo ""
echo "[2] Subnet router accessibility..."
test_tailscale_ping client-1 subnet-router

echo ""
echo "[3] Private network through subnet router..."
test_http client-1 "http://192.168.50.10:80" "web-app via subnet"

echo ""
echo "Results: $PASS passed, $FAIL failed"

if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
