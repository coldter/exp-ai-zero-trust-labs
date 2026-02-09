#!/usr/bin/env bash
# =============================================================================
# Generate Normal Traffic
# =============================================================================
# Sends additional normal auth/access events to the event generator log.
# This simulates a burst of regular user activity to establish a baseline
# in the dashboards.
#
# Usage: bash scripts/generate-normal-traffic.sh [duration_seconds]
# Default duration: 30 seconds

set -euo pipefail

DURATION="${1:-30}"
LOG_FILE="/tmp/zt-normal-traffic.log"

USERS=("alice" "bob" "charlie" "diana" "frank" "grace")
SERVICES=("auth-api" "user-api" "payment-api" "data-api")
RESOURCES=("/api/users" "/api/payments" "/api/data/export" "/api/sessions")
CITIES=("New York" "London" "Tokyo" "Berlin")

echo "Generating normal traffic for ${DURATION} seconds..."
echo "Events will appear in Grafana dashboards within a few seconds."

START=$(date +%s)
COUNT=0

while true; do
    NOW=$(date +%s)
    ELAPSED=$((NOW - START))
    if [ "$ELAPSED" -ge "$DURATION" ]; then
        break
    fi

    USER="${USERS[$((RANDOM % ${#USERS[@]}))]}"
    SERVICE="${SERVICES[$((RANDOM % ${#SERVICES[@]}))]}"
    RESOURCE="${RESOURCES[$((RANDOM % ${#RESOURCES[@]}))]}"
    CITY="${CITIES[$((RANDOM % ${#CITIES[@]}))]}"
    IP="10.0.$((RANDOM % 5)).$((10 + RANDOM % 50))"
    CORR_ID="corr-$(printf '%04x%04x' $RANDOM $RANDOM)"

    # 80% success, 15% access, 5% failure (normal ratio)
    ROLL=$((RANDOM % 20))
    if [ "$ROLL" -lt 16 ]; then
        EVENT_TYPE="auth_success"
        SEVERITY="info"
        DETAILS="Login successful, MFA verified"
    elif [ "$ROLL" -lt 19 ]; then
        EVENT_TYPE="access_granted"
        SEVERITY="info"
        DETAILS="Access granted by policy"
    else
        EVENT_TYPE="auth_failure"
        SEVERITY="warning"
        DETAILS="Invalid credentials (typo)"
    fi

    # Write directly to the shared volume via docker exec
    JSON=$(jq -cn \
        --arg ts "$(date -u +%Y-%m-%dT%H:%M:%S.000Z)" \
        --arg et "$EVENT_TYPE" \
        --arg u "$USER" \
        --arg ip "$IP" \
        --arg geo "$CITY" \
        --arg svc "$SERVICE" \
        --arg res "$RESOURCE" \
        --arg m "POST" \
        --arg sev "$SEVERITY" \
        --arg det "$DETAILS" \
        --arg cid "$CORR_ID" \
        '{timestamp:$ts,event_type:$et,user:$u,source_ip:$ip,geo_location:$geo,service:$svc,resource:$res,method:$m,severity:$sev,details:$det,correlation_id:$cid}')

    docker exec zt-event-generator sh -c "echo '$JSON' >> /var/log/app/events.log" 2>/dev/null || true

    COUNT=$((COUNT + 1))
    sleep 0.5
done

echo "Generated $COUNT normal events in ${DURATION} seconds."
