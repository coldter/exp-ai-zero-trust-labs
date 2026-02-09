#!/usr/bin/env bash
# =============================================================================
# Auth Server -- Token issuer for Lab 13
# =============================================================================
# Endpoints:
#   POST /auth/login     -- Authenticate with username/password, get a JWT
#   GET  /auth/validate  -- Validate a token (Authorization: Bearer <token>)
#   POST /auth/revoke    -- Revoke a token
#   GET  /health         -- Health check
#
# INTENTIONAL VULNERABILITY: In debug mode, tokens are logged.
# This is the vector for Scenario 1 (token theft from logs).
# =============================================================================
set -euo pipefail

PORT=8081
LOG_FILE="/var/log/auth/auth.log"
JWT_SECRET="${JWT_SECRET:-lab13-secret-key}"
TOKEN_TTL="${TOKEN_TTL:-3600}"
RATE_LIMIT_ENABLED="${RATE_LIMIT_ENABLED:-false}"
RATE_LIMIT_MAX="${RATE_LIMIT_MAX:-100}"

# In-memory token store and revocation list (simple associative arrays)
declare -A TOKENS
declare -A REVOKED
declare -A LOGIN_ATTEMPTS

# Load users from config
CONFIG_FILE="/etc/auth/config.json"

log_event() {
    local level="$1" event="$2" details="$3"
    local ts
    ts=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
    local entry
    entry=$(jq -cn --arg ts "$ts" --arg l "$level" --arg e "$event" --arg d "$details" \
        '{timestamp:$ts,level:$l,event:$e,details:$d}')
    echo "$entry" >> "$LOG_FILE"
    echo "[$level] $event: $details"
}

# Simple base64url encoding (JWT-compatible)
b64url() {
    openssl base64 -e -A | tr '+/' '-_' | tr -d '='
}

# Create a simple JWT-like token (educational; not production-grade)
create_token() {
    local user="$1" role="$2"
    local now
    now=$(date +%s)
    local exp=$((now + TOKEN_TTL))
    local jti
    jti=$(openssl rand -hex 16)

    local header='{"alg":"HS256","typ":"JWT"}'
    local payload
    payload=$(jq -cn --arg u "$user" --arg r "$role" --arg iat "$now" --arg exp "$exp" --arg jti "$jti" \
        '{sub:$u,role:$r,iat:($iat|tonumber),exp:($exp|tonumber),jti:$jti}')

    local h
    h=$(printf '%s' "$header" | b64url)
    local p
    p=$(printf '%s' "$payload" | b64url)
    local sig
    sig=$(printf '%s.%s' "$h" "$p" | openssl dgst -sha256 -hmac "$JWT_SECRET" -binary | b64url)

    local token="${h}.${p}.${sig}"

    # Store token for validation
    TOKENS["$jti"]="$user|$role|$exp"

    echo "$token"
}

# Validate a token and return the payload
validate_token() {
    local token="$1"
    # Extract payload
    local payload_b64
    payload_b64=$(echo "$token" | cut -d. -f2)
    # Add padding
    local padded="$payload_b64"
    case $((${#padded} % 4)) in
        2) padded="${padded}==" ;;
        3) padded="${padded}=" ;;
    esac
    local payload
    payload=$(echo "$padded" | tr '-_' '+/' | openssl base64 -d -A 2>/dev/null)

    if [ -z "$payload" ]; then
        echo "INVALID"
        return 1
    fi

    local jti
    jti=$(echo "$payload" | jq -r '.jti // empty')
    local exp
    exp=$(echo "$payload" | jq -r '.exp // 0')
    local now
    now=$(date +%s)

    # Check revocation
    if [ -n "${REVOKED[$jti]:-}" ]; then
        echo "REVOKED"
        return 1
    fi

    # Check expiration
    if [ "$now" -gt "$exp" ]; then
        echo "EXPIRED"
        return 1
    fi

    echo "$payload"
    return 0
}

# Handle HTTP requests
handle_request() {
    local request_line=""
    local content_length=0
    local body=""

    # Read the request line
    read -r request_line
    local method path _
    method=$(echo "$request_line" | awk '{print $1}')
    path=$(echo "$request_line" | awk '{print $2}')

    # Read headers
    while IFS= read -r header; do
        header=$(echo "$header" | tr -d '\r\n')
        [ -z "$header" ] && break
        case "$header" in
            Content-Length:*|content-length:*)
                content_length=$(echo "$header" | awk '{print $2}')
                ;;
            Authorization:*|authorization:*)
                auth_header=$(echo "$header" | sed 's/^[Aa]uthorization: *//')
                ;;
        esac
    done

    # Read body if present
    if [ "$content_length" -gt 0 ] 2>/dev/null; then
        body=$(head -c "$content_length")
    fi

    # Route requests
    case "$method $path" in
        "GET /health")
            local resp='{"status":"healthy"}'
            printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
            ;;

        "POST /auth/login")
            local username password
            username=$(echo "$body" | jq -r '.username // empty')
            password=$(echo "$body" | jq -r '.password // empty')

            if [ -z "$username" ] || [ -z "$password" ]; then
                local err='{"error":"username and password required"}'
                printf "HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "auth_failure" "Missing credentials"
                return
            fi

            # Look up user in config
            local stored_pass
            stored_pass=$(jq -r --arg u "$username" '.users[$u].password // empty' "$CONFIG_FILE")
            local role
            role=$(jq -r --arg u "$username" '.users[$u].role // "user"' "$CONFIG_FILE")

            if [ "$stored_pass" = "$password" ]; then
                local token
                token=$(create_token "$username" "$role")

                local resp
                resp=$(jq -cn --arg t "$token" --arg u "$username" --arg r "$role" --arg ttl "$TOKEN_TTL" \
                    '{token:$t,user:$u,role:$r,expires_in:($ttl|tonumber)}')

                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"

                # VULNERABILITY: Debug logging includes the token
                log_event "info" "auth_success" "User $username authenticated, role=$role, token=$token"
            else
                local err='{"error":"invalid credentials"}'
                printf "HTTP/1.1 401 Unauthorized\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "auth_failure" "Invalid password for user $username"
            fi
            ;;

        "GET /auth/validate")
            local token="${auth_header#Bearer }"
            if [ -z "$token" ] || [ "$token" = "$auth_header" ]; then
                local err='{"error":"Bearer token required"}'
                printf "HTTP/1.1 401 Unauthorized\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                return
            fi

            local result
            result=$(validate_token "$token")
            local rc=$?

            if [ $rc -eq 0 ]; then
                local resp
                resp=$(jq -cn --argjson p "$result" '{valid:true,payload:$p}')
                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
                local user
                user=$(echo "$result" | jq -r '.sub')
                log_event "info" "token_validated" "Token valid for user $user"
            else
                local err
                err=$(jq -cn --arg r "$result" '{valid:false,reason:$r}')
                printf "HTTP/1.1 401 Unauthorized\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                log_event "warning" "token_invalid" "Token validation failed: $result"
            fi
            ;;

        "POST /auth/revoke")
            local token_to_revoke
            token_to_revoke=$(echo "$body" | jq -r '.token // empty')
            if [ -z "$token_to_revoke" ]; then
                local err='{"error":"token field required"}'
                printf "HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
                return
            fi

            # Extract JTI from token
            local payload_b64
            payload_b64=$(echo "$token_to_revoke" | cut -d. -f2)
            local padded="$payload_b64"
            case $((${#padded} % 4)) in
                2) padded="${padded}==" ;;
                3) padded="${padded}=" ;;
            esac
            local jti
            jti=$(echo "$padded" | tr '-_' '+/' | openssl base64 -d -A 2>/dev/null | jq -r '.jti // empty')

            if [ -n "$jti" ]; then
                REVOKED["$jti"]=1
                local resp='{"revoked":true}'
                printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
                log_event "info" "token_revoked" "Token $jti revoked"
            else
                local err='{"error":"invalid token format"}'
                printf "HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
            fi
            ;;

        "GET /auth/tokens")
            # List active tokens (admin diagnostic endpoint)
            local count=${#TOKENS[@]}
            local resp
            resp=$(jq -cn --arg c "$count" '{active_tokens:($c|tonumber)}')
            printf "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#resp}" "$resp"
            ;;

        *)
            local err='{"error":"not found"}'
            printf "HTTP/1.1 404 Not Found\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "${#err}" "$err"
            ;;
    esac
}

# Main server loop
echo "[auth-server] Starting on port $PORT..."
echo "[auth-server] JWT secret: ${JWT_SECRET:0:8}..."
echo "[auth-server] Token TTL: ${TOKEN_TTL}s"
echo "[auth-server] Rate limiting: $RATE_LIMIT_ENABLED"
log_event "info" "server_start" "Auth server started on port $PORT"

touch "$LOG_FILE"

while true; do
    ncat -l -p "$PORT" -c 'bash -c "$(cat /usr/local/bin/auth-server.sh | grep -A999 "^handle_request()" | head -n -10); handle_request"' 2>/dev/null || true
done
