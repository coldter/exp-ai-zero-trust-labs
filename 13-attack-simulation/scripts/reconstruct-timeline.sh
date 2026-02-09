#!/usr/bin/env bash
# =============================================================================
# Attack Timeline Reconstruction
# =============================================================================
# Rebuilds the attack narrative from log files after running scenarios.
# In a real incident, timeline reconstruction is critical for understanding
# what happened, when, and what was accessed.
# =============================================================================
set -euo pipefail

echo "================================================================"
echo "  Attack Timeline Reconstruction"
echo "================================================================"
echo ""

# Collect auth logs
echo "--- Auth Server Events ---"
echo ""
if docker exec zt-log-collector test -f /var/log/auth/auth.log 2>/dev/null; then
    docker exec zt-log-collector cat /var/log/auth/auth.log 2>/dev/null | \
        jq -r '[.timestamp, .level, .event, .details] | @tsv' 2>/dev/null | \
        sort | \
        while IFS=$'\t' read -r ts level event details; do
            printf "  [%s] %-8s %-20s %s\n" "$ts" "$level" "$event" "${details:0:80}"
        done
    echo ""
else
    echo "  No auth logs found. Run scenarios first."
fi

# Collect API logs
echo "--- API Server Events ---"
echo ""
if docker exec zt-log-collector test -f /var/log/api/api.log 2>/dev/null; then
    docker exec zt-log-collector cat /var/log/api/api.log 2>/dev/null | \
        jq -r '[.timestamp, .level, .event, .details] | @tsv' 2>/dev/null | \
        sort | \
        while IFS=$'\t' read -r ts level event details; do
            printf "  [%s] %-8s %-20s %s\n" "$ts" "$level" "$event" "${details:0:80}"
        done
    echo ""
else
    echo "  No API logs found. Run scenarios first."
fi

# Collect attack scenario results
echo "--- Attack Scenario Results ---"
echo ""
for scenario_log in /var/log/attack/scenario-*.log; do
    if docker exec zt-log-collector test -f "$scenario_log" 2>/dev/null; then
        docker exec zt-log-collector cat "$scenario_log" 2>/dev/null | jq . 2>/dev/null
        echo ""
    fi
done 2>/dev/null || echo "  No scenario results found. Run scenarios first."

# Summary
echo "--- Timeline Summary ---"
echo ""
AUTH_EVENTS=$(docker exec zt-log-collector sh -c 'cat /var/log/auth/auth.log 2>/dev/null | wc -l' 2>/dev/null || echo "0")
API_EVENTS=$(docker exec zt-log-collector sh -c 'cat /var/log/api/api.log 2>/dev/null | wc -l' 2>/dev/null || echo "0")
AUTH_FAILURES=$(docker exec zt-log-collector sh -c 'cat /var/log/auth/auth.log 2>/dev/null | grep "auth_failure" | wc -l' 2>/dev/null || echo "0")
ACCESS_DENIED=$(docker exec zt-log-collector sh -c 'cat /var/log/api/api.log 2>/dev/null | grep "access_denied" | wc -l' 2>/dev/null || echo "0")

echo "  Total auth events:     $AUTH_EVENTS"
echo "  Total API events:      $API_EVENTS"
echo "  Auth failures:         $AUTH_FAILURES"
echo "  Access denied:         $ACCESS_DENIED"
echo ""
echo "  In a real incident, this timeline would be used to:"
echo "    1. Determine initial compromise time"
echo "    2. Identify all accessed resources"
echo "    3. Calculate total blast radius"
echo "    4. Document the incident for the post-mortem"
