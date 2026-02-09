#!/usr/bin/env bash
# =============================================================================
# Scenario 1: Token Theft & Replay
# =============================================================================
# EDUCATIONAL PURPOSE ONLY -- runs against your own local Docker environment.
#
# Attack narrative:
#   1. A legitimate user (alice) logs in and gets a token
#   2. The attacker finds the token in the auth server's debug logs
#   3. The attacker replays the stolen token to access resources
#   4. We measure what the attacker can access (blast radius)
#   5. The token is revoked, and we verify the attacker is locked out
#
# This demonstrates why:
#   - Tokens should NEVER appear in logs
#   - Short token TTLs limit blast radius
#   - Token binding (DPoP) prevents replay
# =============================================================================
set -euo pipefail

AUTH_URL="http://auth-server:8081"
API_URL="http://api-server:8082"

echo "================================================================"
echo "  SCENARIO 1: Token Theft & Replay"
echo "================================================================"
echo ""
echo "  This scenario demonstrates how an attacker can steal a token"
echo "  from server logs and replay it to access resources."
echo ""

# --- Step 1: Legitimate user authenticates ---
echo "--- Step 1: Legitimate user 'alice' authenticates ---"
echo ""
LOGIN_RESPONSE=$(curl -sf -X POST "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"alice","password":"alice-secure-pass-2024"}')

echo "  Login response:"
echo "  $LOGIN_RESPONSE" | jq .
LEGITIMATE_TOKEN=$(echo "$LOGIN_RESPONSE" | jq -r '.token')
echo ""
echo "  Alice now has a valid token (role: admin, TTL: 3600s)"
echo ""

sleep 1

# --- Step 2: Attacker steals token from logs ---
echo "--- Step 2: Attacker steals token from auth server logs ---"
echo ""
echo "  In a real attack, tokens leak through:"
echo "    - Debug logs (our vulnerability here)"
echo "    - Environment variables"
echo "    - Browser developer tools"
echo "    - Network interception (without TLS)"
echo ""

# The auth server logs tokens in debug mode (intentional vulnerability)
STOLEN_TOKEN=$(cat /var/log/auth/auth.log 2>/dev/null | jq -r 'select(.event=="auth_success") | .details' | tail -1 | grep -o 'token=.*' | cut -d= -f2)

if [ -z "$STOLEN_TOKEN" ]; then
    echo "  [!] Could not extract token from logs. Using direct token."
    STOLEN_TOKEN="$LEGITIMATE_TOKEN"
else
    echo "  [!] FOUND TOKEN IN AUTH SERVER LOGS!"
    echo "  Stolen token: ${STOLEN_TOKEN:0:50}..."
fi
echo ""

sleep 1

# --- Step 3: Attacker replays the stolen token ---
echo "--- Step 3: Attacker replays the stolen token ---"
echo ""
echo "  The attacker is on a DIFFERENT machine (this container)."
echo "  Attempting to access resources with the stolen token..."
echo ""

ENDPOINTS=("/api/users" "/api/data" "/api/admin" "/api/export" "/api/audit")
ACCESSIBLE=0
DENIED=0
TOTAL=${#ENDPOINTS[@]}

for endpoint in "${ENDPOINTS[@]}"; do
    RESULT=$(curl -sf -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $STOLEN_TOKEN" \
        "$API_URL$endpoint" 2>/dev/null || echo "000")

    if [ "$RESULT" = "200" ]; then
        echo "  [ACCESS] $endpoint -- HTTP $RESULT (attacker CAN access this)"
        ACCESSIBLE=$((ACCESSIBLE + 1))
    elif [ "$RESULT" = "403" ]; then
        echo "  [DENIED] $endpoint -- HTTP $RESULT (policy blocked)"
        DENIED=$((DENIED + 1))
    else
        echo "  [ERROR]  $endpoint -- HTTP $RESULT"
        DENIED=$((DENIED + 1))
    fi
done

echo ""
echo "  BLAST RADIUS: $ACCESSIBLE of $TOTAL endpoints accessible"
echo "  The attacker has alice's admin token and can access $ACCESSIBLE endpoints."
echo ""

sleep 1

# --- Step 4: Record what the attacker accessed ---
echo "--- Step 4: Data the attacker could exfiltrate ---"
echo ""

echo "  Attempting data export with stolen token..."
EXPORT_RESULT=$(curl -sf -H "Authorization: Bearer $STOLEN_TOKEN" "$API_URL/api/export" 2>/dev/null || echo '{"error":"failed"}')
echo "  Export result: $EXPORT_RESULT" | jq . 2>/dev/null || echo "  $EXPORT_RESULT"
echo ""

# --- Step 5: Containment -- Revoke the token ---
echo "--- Step 5: CONTAINMENT -- Revoking the stolen token ---"
echo ""
echo "  Sending revocation request to auth server..."

REVOKE_RESULT=$(curl -sf -X POST "$AUTH_URL/auth/revoke" \
    -H "Content-Type: application/json" \
    -d "{\"token\":\"$STOLEN_TOKEN\"}")
echo "  Revocation response: $REVOKE_RESULT"
echo ""

sleep 1

# --- Step 6: Verify containment ---
echo "--- Step 6: Verify attacker is locked out ---"
echo ""

for endpoint in "/api/users" "/api/data"; do
    RESULT=$(curl -sf -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $STOLEN_TOKEN" \
        "$API_URL$endpoint" 2>/dev/null || echo "000")
    echo "  $endpoint -- HTTP $RESULT (should be 401 after revocation)"
done

echo ""
echo "================================================================"
echo "  SCENARIO 1 SUMMARY"
echo "================================================================"
echo ""
echo "  Attack vector:    Token stolen from debug logs"
echo "  Blast radius:     $ACCESSIBLE of $TOTAL endpoints"
echo "  Containment:      Token revoked"
echo "  Time to detect:   Manual (no automated detection)"
echo ""
echo "  LESSONS:"
echo "    1. NEVER log tokens, even in debug mode"
echo "    2. Use short TTLs to limit damage window"
echo "    3. Token binding (DPoP) prevents replay from other devices"
echo "    4. Automated detection of token reuse from new IPs is critical"
echo ""
echo "  Log file: /var/log/attack/scenario-1.log"

# Save results
mkdir -p /var/log/attack
cat > /var/log/attack/scenario-1.log <<EOF
{
    "scenario": "token-theft-replay",
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "blast_radius": {"accessible": $ACCESSIBLE, "total": $TOTAL},
    "token_revoked": true,
    "attack_vector": "debug_log_token_leak"
}
EOF
