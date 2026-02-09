#!/usr/bin/env bash
# =============================================================================
# Trigger Impossible Travel Detection
# =============================================================================
# Simulates a single user logging in from two distant cities within seconds.
# This is a high-confidence indicator of credential compromise.
#
# In production, you'd detect this by comparing the user's login locations
# and checking if physical travel between them is possible in the elapsed time.

set -euo pipefail

USER="${1:-charlie}"
CITY1="London"
CITY2="Sydney"

echo "Simulating impossible travel for user '$USER'..."
echo "  Login 1: $CITY1"
echo "  Login 2: $CITY2 (5 seconds later)"
echo ""

# Login from city 1
TS1=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
JSON1=$(jq -cn --arg ts "$TS1" --arg u "$USER" --arg c "$CITY1" \
    '{timestamp:$ts,event_type:"auth_success",user:$u,source_ip:"10.0.1.10",geo_location:$c,service:"auth-api",resource:"/api/auth/login",method:"POST",severity:"info",details:("Login from " + $c),correlation_id:"impossible-travel-test-1"}')
docker exec zt-event-generator sh -c "echo '$JSON1' >> /var/log/app/events.log"
echo "  [$(date -u +%H:%M:%S)] Logged in from $CITY1"

sleep 5

# Login from city 2 (physically impossible in 5 seconds)
TS2=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
JSON2=$(jq -cn --arg ts "$TS2" --arg u "$USER" --arg c "$CITY2" \
    '{timestamp:$ts,event_type:"auth_success",user:$u,source_ip:"10.0.3.70",geo_location:$c,service:"auth-api",resource:"/api/auth/login",method:"POST",severity:"critical",details:("IMPOSSIBLE TRAVEL: Login from " + $c + " seconds after " + "'"$CITY1"'"),correlation_id:"impossible-travel-test-2"}')
docker exec zt-event-generator sh -c "echo '$JSON2' >> /var/log/app/events.log"
echo "  [$(date -u +%H:%M:%S)] Logged in from $CITY2"

# Bump the impossible travel counter
docker exec zt-event-generator sh -c '
    current=$(grep "impossible_travel_events_total" /tmp/metrics | grep -v "^#" | awk "{print \$2}")
    new=$((current + 1))
    sed -i "s/^impossible_travel_events_total.*/impossible_travel_events_total $new/" /tmp/metrics
' 2>/dev/null || true

echo ""
echo "Impossible travel event generated."
echo "Check: http://localhost:3000/d/security-alerts"
