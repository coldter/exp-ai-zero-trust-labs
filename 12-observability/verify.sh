#!/usr/bin/env bash
# =============================================================================
# Lab 12 Verification Script
# =============================================================================
# Tests that all observability stack components are running correctly:
# 1. All services are healthy (Loki, Prometheus, Alertmanager, Grafana, event gen)
# 2. Logs are flowing to Loki
# 3. Metrics are being scraped by Prometheus
# 4. Grafana dashboards are loaded
# 5. Alert rules are configured

set -euo pipefail

PASS=0
FAIL=0
TOTAL=0

check() {
    local name="$1"
    local result="$2"
    TOTAL=$((TOTAL + 1))
    if [ "$result" -eq 0 ]; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name"
        FAIL=$((FAIL + 1))
    fi
}

echo "============================================"
echo "  Lab 12: Observability Stack Verification"
echo "============================================"
echo ""

# --- Service Health Checks ---
echo "Service Health:"

# Loki
curl -sf http://localhost:3100/ready > /dev/null 2>&1
check "Loki is healthy" $?

# Prometheus
curl -sf http://localhost:9090/-/healthy > /dev/null 2>&1
check "Prometheus is healthy" $?

# Alertmanager
curl -sf http://localhost:9093/-/healthy > /dev/null 2>&1
check "Alertmanager is healthy" $?

# Grafana
curl -sf http://localhost:3000/api/health > /dev/null 2>&1
check "Grafana is healthy" $?

# Event generator (metrics endpoint)
curl -sf http://localhost:8080/metrics > /dev/null 2>&1
check "Event generator is running" $?

echo ""

# --- Data Flow Checks ---
echo "Data Flow:"

# Logs in Loki (query for any events in the last 5 minutes)
LOKI_RESULT=$(curl -sf "http://localhost:3100/loki/api/v1/query?query={job=%22event-generator%22}&limit=1" 2>/dev/null | jq '.data.result | length' 2>/dev/null || echo "0")
[ "$LOKI_RESULT" -gt 0 ] 2>/dev/null
check "Logs flowing to Loki" $?

# Prometheus has event generator metrics
PROM_RESULT=$(curl -sf "http://localhost:9090/api/v1/query?query=auth_events_total" 2>/dev/null | jq '.data.result | length' 2>/dev/null || echo "0")
[ "$PROM_RESULT" -gt 0 ] 2>/dev/null
check "Metrics in Prometheus" $?

# Prometheus can scrape event generator
PROM_TARGETS=$(curl -sf "http://localhost:9090/api/v1/targets" 2>/dev/null | jq '[.data.activeTargets[] | select(.health=="up")] | length' 2>/dev/null || echo "0")
[ "$PROM_TARGETS" -ge 2 ] 2>/dev/null
check "Prometheus targets are up (>= 2)" $?

echo ""

# --- Dashboard Checks ---
echo "Grafana Dashboards:"

# Auth overview dashboard
curl -sf "http://localhost:3000/api/dashboards/uid/auth-overview" > /dev/null 2>&1
check "Auth Overview dashboard loaded" $?

# Access patterns dashboard
curl -sf "http://localhost:3000/api/dashboards/uid/access-patterns" > /dev/null 2>&1
check "Access Patterns dashboard loaded" $?

# Security alerts dashboard
curl -sf "http://localhost:3000/api/dashboards/uid/security-alerts" > /dev/null 2>&1
check "Security Alerts dashboard loaded" $?

echo ""

# --- Alert Rules ---
echo "Alert Rules:"

RULES_COUNT=$(curl -sf "http://localhost:9090/api/v1/rules" 2>/dev/null | jq '.data.groups[].rules | length' 2>/dev/null || echo "0")
[ "$RULES_COUNT" -gt 0 ] 2>/dev/null
check "Alert rules loaded in Prometheus" $?

echo ""

# --- Datasources ---
echo "Grafana Datasources:"

DS_COUNT=$(curl -sf "http://localhost:3000/api/datasources" 2>/dev/null | jq 'length' 2>/dev/null || echo "0")
[ "$DS_COUNT" -ge 2 ] 2>/dev/null
check "Grafana has >= 2 datasources (Loki + Prometheus)" $?

echo ""

# --- Summary ---
echo "============================================"
echo "  Results: $PASS passed, $FAIL failed (of $TOTAL)"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "Some checks failed. Services may still be starting up."
    echo "Wait 30 seconds and run 'make test' again."
    exit 1
fi

echo ""
echo "All checks passed. The observability stack is fully operational."
echo ""
echo "Next steps:"
echo "  1. Open Grafana: http://localhost:3000"
echo "  2. Generate traffic: make generate-traffic"
echo "  3. Trigger alerts: make trigger-alert"
