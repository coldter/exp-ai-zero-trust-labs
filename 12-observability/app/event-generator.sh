#!/usr/bin/env bash
# =============================================================================
# Event Generator: produces realistic structured JSON auth/access logs
# =============================================================================
# This script simulates a zero-trust authentication and access system.
# It generates JSON log events that Promtail ships to Loki, and updates
# Prometheus metrics counters.
#
# Event types:
#   auth_success     - Successful login
#   auth_failure     - Failed login attempt
#   session_create   - New session established
#   session_destroy  - Session terminated (logout or expiry)
#   privilege_change - User privileges modified
#   access_granted   - Resource access allowed
#   access_denied    - Resource access blocked by policy
#
# Each event includes:
#   timestamp, event_type, user, source_ip, geo_location, service,
#   resource, method, correlation_id, severity, details

set -euo pipefail

LOG_FILE="/var/log/app/events.log"
METRICS_FILE="/tmp/metrics"

# --- User pool (simulates real users) ---
USERS=("alice" "bob" "charlie" "diana" "eve" "frank" "grace" "hank")
SERVICES=("auth-api" "user-api" "payment-api" "admin-api" "data-api")
RESOURCES=("/api/users" "/api/payments" "/api/admin/settings" "/api/data/export" "/api/sessions" "/api/tokens" "/api/audit")
METHODS=("GET" "POST" "PUT" "DELETE")
CITIES=("New York" "London" "Tokyo" "Berlin" "Sydney" "Mumbai" "Toronto" "Sao Paulo")
IPS=("10.0.1.10" "10.0.1.20" "10.0.2.30" "10.0.2.40" "192.168.1.100" "172.16.0.50" "10.0.3.60" "10.0.3.70")

# --- Counters for Prometheus metrics ---
declare -A AUTH_COUNTERS
declare -A ACCESS_COUNTERS
ACTIVE_SESSIONS=0
IMPOSSIBLE_TRAVEL=0

# Pick a random element from an array
rand_element() {
    local arr=("$@")
    echo "${arr[$((RANDOM % ${#arr[@]}))]}"
}

# Generate a correlation ID (simulates distributed tracing)
gen_correlation_id() {
    printf "corr-%04x%04x-%04x" $RANDOM $RANDOM $RANDOM
}

# Get current timestamp in ISO 8601 format
now() {
    date -u +"%Y-%m-%dT%H:%M:%S.000Z"
}

# Write a JSON log event to the log file
log_event() {
    local event_type="$1"
    local user="$2"
    local source_ip="$3"
    local geo="$4"
    local service="$5"
    local resource="$6"
    local method="$7"
    local severity="$8"
    local details="$9"
    local corr_id="${10:-$(gen_correlation_id)}"

    local json
    json=$(jq -cn \
        --arg ts "$(now)" \
        --arg et "$event_type" \
        --arg u "$user" \
        --arg ip "$source_ip" \
        --arg geo "$geo" \
        --arg svc "$service" \
        --arg res "$resource" \
        --arg m "$method" \
        --arg sev "$severity" \
        --arg det "$details" \
        --arg cid "$corr_id" \
        '{
            timestamp: $ts,
            event_type: $et,
            user: $u,
            source_ip: $ip,
            geo_location: $geo,
            service: $svc,
            resource: $res,
            method: $m,
            severity: $sev,
            details: $det,
            correlation_id: $cid
        }')

    echo "$json" >> "$LOG_FILE"
}

# Update Prometheus metrics file atomically
update_metrics() {
    local tmpfile="/tmp/metrics.tmp"
    cat > "$tmpfile" <<METRICS
# HELP auth_events_total Total authentication events by type
# TYPE auth_events_total counter
$(for key in "${!AUTH_COUNTERS[@]}"; do
    IFS='|' read -r etype uname <<< "$key"
    echo "auth_events_total{event_type=\"${etype}\",user=\"${uname}\"} ${AUTH_COUNTERS[$key]}"
done)
# HELP access_events_total Total access events by service, user, resource, method, and status
# TYPE access_events_total counter
$(for key in "${!ACCESS_COUNTERS[@]}"; do
    IFS='|' read -r svc uname res method status <<< "$key"
    echo "access_events_total{service=\"${svc}\",user=\"${uname}\",resource=\"${res}\",method=\"${method}\",status=\"${status}\"} ${ACCESS_COUNTERS[$key]}"
done)
# HELP active_sessions Current number of active sessions
# TYPE active_sessions gauge
active_sessions $ACTIVE_SESSIONS
# HELP impossible_travel_events_total Count of impossible travel detections
# TYPE impossible_travel_events_total counter
impossible_travel_events_total $IMPOSSIBLE_TRAVEL
METRICS
    mv "$tmpfile" "$METRICS_FILE"
}

# Increment a counter in the AUTH_COUNTERS associative array
inc_auth() {
    local key="$1|$2"  # event_type|user
    AUTH_COUNTERS["$key"]=$(( ${AUTH_COUNTERS["$key"]:-0} + 1 ))
}

# Increment a counter in the ACCESS_COUNTERS associative array
inc_access() {
    local key="$1|$2|$3|$4|$5"  # service|user|resource|method|status
    ACCESS_COUNTERS["$key"]=$(( ${ACCESS_COUNTERS["$key"]:-0} + 1 ))
}

# --- Event generators ---

generate_auth_success() {
    local user=$(rand_element "${USERS[@]}")
    local ip=$(rand_element "${IPS[@]}")
    local geo=$(rand_element "${CITIES[@]}")
    local corr_id=$(gen_correlation_id)

    log_event "auth_success" "$user" "$ip" "$geo" "auth-api" "/api/auth/login" "POST" "info" "Login successful, MFA verified" "$corr_id"
    inc_auth "auth_success" "$user"

    # Also create a session
    ACTIVE_SESSIONS=$((ACTIVE_SESSIONS + 1))
    log_event "session_create" "$user" "$ip" "$geo" "auth-api" "/api/sessions" "POST" "info" "Session created, TTL=3600s" "$corr_id"

    # Followed by an access event (correlated)
    local svc=$(rand_element "${SERVICES[@]}")
    local res=$(rand_element "${RESOURCES[@]}")
    local method=$(rand_element "${METHODS[@]}")
    log_event "access_granted" "$user" "$ip" "$geo" "$svc" "$res" "$method" "info" "Access granted by policy" "$corr_id"
    inc_access "$svc" "$user" "$res" "$method" "granted"
}

generate_auth_failure() {
    local user=$(rand_element "${USERS[@]}")
    local ip=$(rand_element "${IPS[@]}")
    local geo=$(rand_element "${CITIES[@]}")

    log_event "auth_failure" "$user" "$ip" "$geo" "auth-api" "/api/auth/login" "POST" "warning" "Invalid credentials" "$(gen_correlation_id)"
    inc_auth "auth_failure" "$user"
}

generate_access_denied() {
    local user=$(rand_element "${USERS[@]}")
    local ip=$(rand_element "${IPS[@]}")
    local geo=$(rand_element "${CITIES[@]}")
    local svc=$(rand_element "${SERVICES[@]}")
    local res=$(rand_element "${RESOURCES[@]}")
    local method=$(rand_element "${METHODS[@]}")

    log_event "access_denied" "$user" "$ip" "$geo" "$svc" "$res" "$method" "warning" "Policy denied: insufficient scope" "$(gen_correlation_id)"
    inc_access "$svc" "$user" "$res" "$method" "denied"
}

generate_session_destroy() {
    local user=$(rand_element "${USERS[@]}")
    local ip=$(rand_element "${IPS[@]}")
    local geo=$(rand_element "${CITIES[@]}")

    if [ $ACTIVE_SESSIONS -gt 0 ]; then
        ACTIVE_SESSIONS=$((ACTIVE_SESSIONS - 1))
    fi
    log_event "session_destroy" "$user" "$ip" "$geo" "auth-api" "/api/sessions" "DELETE" "info" "Session expired (TTL reached)" "$(gen_correlation_id)"
}

generate_privilege_change() {
    local user=$(rand_element "${USERS[@]}")
    local ip=$(rand_element "${IPS[@]}")
    local geo=$(rand_element "${CITIES[@]}")

    log_event "privilege_change" "$user" "$ip" "$geo" "admin-api" "/api/admin/roles" "PUT" "critical" "Role changed from user to admin" "$(gen_correlation_id)"
    inc_auth "privilege_change" "$user"
}

# --- Main loop: generate a mix of normal events ---
echo "[event-generator] Starting normal event generation..."
echo "[event-generator] Log file: $LOG_FILE"
echo "[event-generator] Metrics file: $METRICS_FILE"

# Touch the log file so the healthcheck passes immediately
touch "$LOG_FILE"

cycle=0
while true; do
    cycle=$((cycle + 1))

    # Normal traffic pattern: mostly successes, some failures, rare privilege changes
    case $((RANDOM % 20)) in
        0|1|2|3|4|5|6|7|8|9)  # 50% -- successful auth + access
            generate_auth_success
            ;;
        10|11|12)  # 15% -- failed login
            generate_auth_failure
            ;;
        13|14)  # 10% -- access denied
            generate_access_denied
            ;;
        15|16)  # 10% -- session expiry
            generate_session_destroy
            ;;
        17|18)  # 10% -- just an access event
            local_user=$(rand_element "${USERS[@]}")
            local_ip=$(rand_element "${IPS[@]}")
            local_geo=$(rand_element "${CITIES[@]}")
            local_svc=$(rand_element "${SERVICES[@]}")
            local_res=$(rand_element "${RESOURCES[@]}")
            local_method=$(rand_element "${METHODS[@]}")
            log_event "access_granted" "$local_user" "$local_ip" "$local_geo" "$local_svc" "$local_res" "$local_method" "info" "Access granted by policy" "$(gen_correlation_id)"
            inc_access "$local_svc" "$local_user" "$local_res" "$local_method" "granted"
            ;;
        19)  # 5% -- privilege change (rare in normal traffic)
            generate_privilege_change
            ;;
    esac

    # Update Prometheus metrics every 5 cycles
    if [ $((cycle % 5)) -eq 0 ]; then
        update_metrics
    fi

    # Sleep 1-3 seconds between events (realistic spacing)
    sleep $((1 + RANDOM % 3))
done
