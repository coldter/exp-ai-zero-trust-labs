#!/usr/bin/env bash
# =============================================================================
# API Server -- Resource gateway for Lab 13
# =============================================================================
# Validates tokens against the auth server and serves protected resources.
#
# Endpoints:
#   GET /health         -- Health check (no auth required)
#   GET /api/users      -- List users (requires user or admin role)
#   GET /api/data       -- Sample data (requires any valid token)
#   GET /api/admin      -- Admin panel (requires admin role)
#   GET /api/export     -- Data export (requires admin role)
#   GET /api/audit      -- Audit log (requires admin role)
#   GET /api/db-check   -- Direct database connectivity check
# =============================================================================
set -euo pipefail

PORT=8082
AUTH_URL="${AUTH_SERVER_URL:-http://auth-server:8081}"
LOG_FILE="/var/log/api/api.log"

log_event() {
    local level="$1" event="$2" details="$3"
    local ts
    ts=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
    echo "{\"timestamp\":\"$ts\",\"level\":\"$level\",\"event\":\"$event\",\"details\":\"$details\"}" >> "$LOG_FILE"
}

handle_request() {
    local request_line=""
    local auth_header=""

    read -r request_line
    local method path _
    method=$(echo "$request_line" | awk '{print $1}')
    path=$(echo "$request_line" | awk '{print $2}')

    # Read headers
    while IFS= read -r header; do
        header=$(echo "$header" | tr -d '\r\n')
        [ -z "$header" ] && break
        case "$header" in
            Authorization:*|authorization:*)
                auth_header=$(echo "$header" | sed 's/^[Aa]uthorization: *//')
                ;;
        esac
    done

    # Health check (no auth)
    if [ "$path" = "/health" ]; then
        local resp='{"status":"healthy"}'
        printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
        return
    fi

    # All other endpoints require a valid token
    if [ -z "$auth_header" ]; then
        local err='{"error":"Authorization header required"}'
        printf "HTTP/1.1 401 Unauthorized\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
        log_event "warning" "access_denied" "No auth header for $method $path"
        return
    fi

    # Validate token with auth server
    local validation
    validation=$(curl -sf -H "Authorization: $auth_header" "$AUTH_URL/auth/validate" 2>/dev/null || echo '{"valid":false}')
    local valid
    valid=$(echo "$validation" | jq -r '.valid // false')

    if [ "$valid" != "true" ]; then
        local reason
        reason=$(echo "$validation" | jq -r '.reason // "unknown"')
        local err
        err=$(jq -cn --arg r "$reason" '{error:"token invalid",reason:$r}')
        printf "HTTP/1.1 401 Unauthorized\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
        log_event "warning" "access_denied" "Invalid token for $method $path, reason=$reason"
        return
    fi

    local user role
    user=$(echo "$validation" | jq -r '.payload.sub // "unknown"')
    role=$(echo "$validation" | jq -r '.payload.role // "unknown"')

    # Route to endpoint
    case "$path" in
        /api/users)
            if [ "$role" = "admin" ] || [ "$role" = "user" ]; then
                local resp='{"users":["alice","bob","charlie","diana","eve"],"count":5}'
                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
                log_event "info" "access_granted" "User $user ($role) accessed $path"
            else
                local err='{"error":"insufficient permissions","required":"user or admin"}'
                printf "HTTP/1.1 403 Forbidden\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "access_denied" "User $user ($role) denied access to $path"
            fi
            ;;
        /api/data)
            local resp='{"records":[{"id":1,"type":"customer","name":"Acme Corp"},{"id":2,"type":"customer","name":"Widget Inc"},{"id":3,"type":"order","amount":1500}],"count":3}'
            printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
            log_event "info" "access_granted" "User $user ($role) accessed $path"
            ;;
        /api/admin)
            if [ "$role" = "admin" ]; then
                local resp='{"admin_panel":true,"settings":{"mfa":"enabled","audit":"enabled","retention":"90d"}}'
                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
                log_event "info" "access_granted" "User $user ($role) accessed admin panel"
            else
                local err='{"error":"admin role required"}'
                printf "HTTP/1.1 403 Forbidden\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "access_denied" "User $user ($role) denied access to admin panel"
            fi
            ;;
        /api/export)
            if [ "$role" = "admin" ]; then
                local resp='{"export":true,"records_count":1247,"format":"csv","size_mb":23.4,"status":"ready"}'
                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
                log_event "critical" "data_export" "User $user ($role) initiated data export (1247 records)"
            else
                local err='{"error":"admin role required for export"}'
                printf "HTTP/1.1 403 Forbidden\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "access_denied" "User $user ($role) denied data export"
            fi
            ;;
        /api/audit)
            if [ "$role" = "admin" ]; then
                local resp='{"audit_entries":42,"last_entry":"2024-01-15T10:30:00Z"}'
                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
                log_event "info" "access_granted" "User $user ($role) accessed audit log"
            else
                local err='{"error":"admin role required for audit"}'
                printf "HTTP/1.1 403 Forbidden\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "access_denied" "User $user ($role) denied audit log access"
            fi
            ;;
        /api/db-check)
            # Direct database connectivity test (lateral movement target)
            local db_result
            db_result="connection_possible"
            local resp
            resp=$(jq -cn --arg r "$db_result" '{db_check:$r,host:"database:5432"}')
            printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
            log_event "info" "db_check" "User $user ($role) checked database connectivity"
            ;;
        *)
            local err='{"error":"endpoint not found"}'
            printf "HTTP/1.1 404 Not Found\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
            ;;
    esac
}

echo "[api-server] Starting on port $PORT..."
echo "[api-server] Auth server: $AUTH_URL"
log_event "info" "server_start" "API server started on port $PORT"

touch "$LOG_FILE"

while true; do
    ncat -l -p "$PORT" -c 'bash -c "$(cat /usr/local/bin/api-server.sh | grep -A999 "^handle_request()" | head -n -10); handle_request"' 2>/dev/null || true
done
