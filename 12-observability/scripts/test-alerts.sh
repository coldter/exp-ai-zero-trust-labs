#!/usr/bin/env bash
# =============================================================================
# Test Alert Rules
# =============================================================================
# Verifies that Prometheus alert rules are loaded and can fire.
# Checks Alertmanager connectivity and alert routing.

set -euo pipefail

PROMETHEUS_URL="http://localhost:9090"
ALERTMANAGER_URL="http://localhost:9093"

echo "Testing alert configuration..."
echo ""

# Check Prometheus rules are loaded
echo -n "  Prometheus rules loaded: "
RULES=$(curl -sf "$PROMETHEUS_URL/api/v1/rules" | jq '.data.groups | length')
if [ "$RULES" -gt 0 ]; then
    echo "YES ($RULES rule groups)"
else
    echo "FAIL (no rule groups found)"
    exit 1
fi

# List all alert rules
echo "  Alert rules:"
curl -sf "$PROMETHEUS_URL/api/v1/rules" | jq -r '.data.groups[].rules[] | "    - \(.name) [\(.state)]"'
echo ""

# Check Alertmanager is reachable
echo -n "  Alertmanager reachable: "
AM_STATUS=$(curl -sf "$ALERTMANAGER_URL/-/healthy" && echo "YES" || echo "FAIL")
echo "$AM_STATUS"

# Check for any currently firing alerts
echo -n "  Currently firing alerts: "
FIRING=$(curl -sf "$ALERTMANAGER_URL/api/v2/alerts" | jq '[.[] | select(.status.state=="active")] | length')
echo "$FIRING"

if [ "$FIRING" -gt 0 ]; then
    echo "  Active alerts:"
    curl -sf "$ALERTMANAGER_URL/api/v2/alerts" | jq -r '.[] | select(.status.state=="active") | "    - \(.labels.alertname) [\(.labels.severity)]"'
fi

echo ""
echo "To trigger alerts, run: make trigger-alert"
