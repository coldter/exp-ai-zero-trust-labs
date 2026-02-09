#!/usr/bin/env bash
# =============================================================================
# Generate Attack Traffic
# =============================================================================
# Simulates three types of attacks to trigger alerting rules:
# 1. Brute force: rapid failed logins (>20 in 5 minutes)
# 2. Impossible travel: same user from distant cities within seconds
# 3. Privilege escalation: user suddenly gets admin role
#
# This is an EDUCATIONAL script for your own lab environment.
# Watch alerts fire in Alertmanager (http://localhost:9093) and
# the Security Alerts dashboard in Grafana (http://localhost:3000).

set -euo pipefail

echo "================================================================"
echo "  ATTACK TRAFFIC GENERATOR (Educational)"
echo "================================================================"
echo ""

# Helper to inject a log event into the container
inject_event() {
    local json="$1"
    docker exec zt-event-generator sh -c "echo '$json' >> /var/log/app/events.log" 2>/dev/null
}

# Update the impossible travel counter
bump_impossible_travel() {
    docker exec zt-event-generator sh -c '
        current=$(grep "impossible_travel_events_total" /tmp/metrics | grep -v "^#" | awk "{print \$2}")
        new=$((current + 1))
        sed -i "s/^impossible_travel_events_total.*/impossible_travel_events_total $new/" /tmp/metrics
    ' 2>/dev/null || true
}

# ---------- Attack 1: Brute Force ----------
echo "[1/3] Brute Force Attack: 30 rapid failed logins..."
echo "      Target: user 'alice' from IP 10.99.99.99"
echo ""

for i in $(seq 1 30); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
    JSON=$(jq -cn \
        --arg ts "$TS" \
        --arg i "$i" \
        '{timestamp:$ts,event_type:"auth_failure",user:"alice",source_ip:"10.99.99.99",geo_location:"Unknown",service:"auth-api",resource:"/api/auth/login",method:"POST",severity:"warning",details:("Brute force attempt #" + $i + " - invalid credentials"),correlation_id:("attack-bf-" + $i)}')
    inject_event "$JSON"
    printf "\r      Attempt %d/30" "$i"
    sleep 0.1
done
echo ""
echo "      [done] Check Alertmanager for BruteForceDetected alert."
echo ""

sleep 2

# ---------- Attack 2: Impossible Travel ----------
echo "[2/3] Impossible Travel: 'bob' logs in from New York, then Tokyo 30s later..."
echo ""

TS1=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
JSON1=$(jq -cn --arg ts "$TS1" '{timestamp:$ts,event_type:"auth_success",user:"bob",source_ip:"10.0.1.10",geo_location:"New York",service:"auth-api",resource:"/api/auth/login",method:"POST",severity:"info",details:"Login successful from New York",correlation_id:"attack-travel-1"}')
inject_event "$JSON1"
echo "      Login from New York at $TS1"

sleep 2

TS2=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
JSON2=$(jq -cn --arg ts "$TS2" '{timestamp:$ts,event_type:"auth_success",user:"bob",source_ip:"10.0.3.60",geo_location:"Tokyo",service:"auth-api",resource:"/api/auth/login",method:"POST",severity:"critical",details:"Login successful from Tokyo - IMPOSSIBLE TRAVEL DETECTED",correlation_id:"attack-travel-2"}')
inject_event "$JSON2"
echo "      Login from Tokyo at $TS2"

bump_impossible_travel
echo "      [done] Check the Security Alerts dashboard for impossible travel."
echo ""

sleep 2

# ---------- Attack 3: Privilege Escalation ----------
echo "[3/3] Privilege Escalation: 'eve' changes from user to admin..."
echo ""

TS3=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
JSON3=$(jq -cn --arg ts "$TS3" '{timestamp:$ts,event_type:"privilege_change",user:"eve",source_ip:"10.0.2.40",geo_location:"Berlin",service:"admin-api",resource:"/api/admin/roles",method:"PUT",severity:"critical",details:"Role changed from user to admin - UNAUTHORIZED ESCALATION",correlation_id:"attack-privesc-1"}')
inject_event "$JSON3"
echo "      Privilege change event injected at $TS3"

# Follow-up: the escalated user accessing sensitive data
sleep 1
TS4=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
JSON4=$(jq -cn --arg ts "$TS4" '{timestamp:$ts,event_type:"access_granted",user:"eve",source_ip:"10.0.2.40",geo_location:"Berlin",service:"data-api",resource:"/api/data/export",method:"POST",severity:"critical",details:"Data export by recently escalated user",correlation_id:"attack-privesc-2"}')
inject_event "$JSON4"
echo "      Data export event injected at $TS4"
echo "      [done] Check Alertmanager for PrivilegeEscalation alert."
echo ""

echo "================================================================"
echo "  All attack traffic generated. Check:"
echo "    Alertmanager: http://localhost:9093"
echo "    Grafana:      http://localhost:3000/d/security-alerts"
echo "================================================================"
