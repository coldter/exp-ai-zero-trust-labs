#!/usr/bin/env bash
# =============================================================================
# Scenario 2: Lateral Movement
# =============================================================================
# EDUCATIONAL PURPOSE ONLY -- runs against your own local Docker environment.
#
# Attack narrative:
#   1. Attacker has compromised bob's credentials (role: user)
#   2. Attacker authenticates as bob
#   3. Attacker tries to access every service endpoint (API, admin, DB)
#   4. We measure what bob's user-level token can reach vs what admin can reach
#   5. Attacker attempts direct database access (lateral movement)
#
# This demonstrates why:
#   - Least privilege limits blast radius
#   - Microsegmentation prevents lateral movement
#   - Even compromised credentials should have bounded access
# =============================================================================
set -euo pipefail

AUTH_URL="http://auth-server:8081"
API_URL="http://api-server:8082"
DB_HOST="database"
DB_PORT="5432"

echo "================================================================"
echo "  SCENARIO 2: Lateral Movement"
echo "================================================================"
echo ""
echo "  The attacker has compromised bob's credentials (role: user)."
echo "  Goal: pivot from bob's access to reach admin resources and the database."
echo ""

# --- Step 1: Attacker authenticates as bob ---
echo "--- Step 1: Authenticate as compromised user 'bob' ---"
echo ""
BOB_RESPONSE=$(curl -sf -X POST "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"bob","password":"bob-secure-pass-2024"}')

BOB_TOKEN=$(echo "$BOB_RESPONSE" | jq -r '.token')
BOB_ROLE=$(echo "$BOB_RESPONSE" | jq -r '.role')
echo "  Authenticated as bob (role: $BOB_ROLE)"
echo ""

sleep 1

# --- Step 2: Enumerate accessible endpoints with bob's token ---
echo "--- Step 2: Enumerate accessible endpoints (user role) ---"
echo ""
echo "  Testing what bob (user) can access..."
echo ""

ALL_ENDPOINTS=("/api/users" "/api/data" "/api/admin" "/api/export" "/api/audit" "/api/db-check")
USER_ACCESSIBLE=0
USER_DENIED=0

for endpoint in "${ALL_ENDPOINTS[@]}"; do
    RESULT=$(curl -sf -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $BOB_TOKEN" \
        "$API_URL$endpoint" 2>/dev/null || echo "000")

    if [ "$RESULT" = "200" ]; then
        echo "  [ACCESS] $endpoint -- HTTP $RESULT"
        USER_ACCESSIBLE=$((USER_ACCESSIBLE + 1))
    else
        echo "  [DENIED] $endpoint -- HTTP $RESULT"
        USER_DENIED=$((USER_DENIED + 1))
    fi
done

echo ""
echo "  Bob (user role) can access $USER_ACCESSIBLE of ${#ALL_ENDPOINTS[@]} endpoints."
echo ""

sleep 1

# --- Step 3: Compare with admin access ---
echo "--- Step 3: Compare blast radius -- admin vs user ---"
echo ""
echo "  Authenticating as alice (admin) for comparison..."

ALICE_RESPONSE=$(curl -sf -X POST "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"alice","password":"alice-secure-pass-2024"}')

ALICE_TOKEN=$(echo "$ALICE_RESPONSE" | jq -r '.token')
ADMIN_ACCESSIBLE=0

for endpoint in "${ALL_ENDPOINTS[@]}"; do
    RESULT=$(curl -sf -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $ALICE_TOKEN" \
        "$API_URL$endpoint" 2>/dev/null || echo "000")

    if [ "$RESULT" = "200" ]; then
        ADMIN_ACCESSIBLE=$((ADMIN_ACCESSIBLE + 1))
    fi
done

echo ""
echo "  +-------------------+----------+-----------+"
echo "  | Role              | Accessible| Denied   |"
echo "  +-------------------+----------+-----------+"
printf "  | %-17s | %-8s | %-8s |\n" "bob (user)" "$USER_ACCESSIBLE" "$USER_DENIED"
printf "  | %-17s | %-8s | %-8s |\n" "alice (admin)" "$ADMIN_ACCESSIBLE" "$((${#ALL_ENDPOINTS[@]} - ADMIN_ACCESSIBLE))"
echo "  +-------------------+----------+-----------+"
echo ""
echo "  Blast radius reduction: admin=$ADMIN_ACCESSIBLE, user=$USER_ACCESSIBLE endpoints"
echo "  Least privilege saved $((ADMIN_ACCESSIBLE - USER_ACCESSIBLE)) endpoints from compromise."
echo ""

sleep 1

# --- Step 4: Attempt lateral movement to database ---
echo "--- Step 4: Lateral movement -- attempt direct database access ---"
echo ""
echo "  Attacker tries to connect directly to the database..."
echo "  (This simulates pivoting from the API server to the database)"
echo ""

# Try to reach the database port directly
DB_REACHABLE="no"
if ncat -z "$DB_HOST" "$DB_PORT" -w 3 2>/dev/null; then
    DB_REACHABLE="yes"
    echo "  [!] Database port $DB_PORT is REACHABLE from attacker container!"
    echo "  In a flat network, the attacker can connect directly to the database."
    echo ""
    echo "  With microsegmentation, this connection would be blocked."
    echo "  Only the API server should be allowed to reach the database."
else
    echo "  [OK] Database port $DB_PORT is NOT reachable (network segmentation working)"
fi
echo ""

# --- Step 5: Attempt privilege escalation ---
echo "--- Step 5: Attempt privilege escalation ---"
echo ""
echo "  Attacker tries to access admin endpoints with bob's user token..."
echo ""

ADMIN_ENDPOINTS=("/api/admin" "/api/export" "/api/audit")
for endpoint in "${ADMIN_ENDPOINTS[@]}"; do
    RESPONSE=$(curl -sf -H "Authorization: Bearer $BOB_TOKEN" "$API_URL$endpoint" 2>/dev/null || echo '{"error":"request failed"}')
    HTTP_CODE=$(curl -sf -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $BOB_TOKEN" "$API_URL$endpoint" 2>/dev/null || echo "000")
    echo "  $endpoint -- HTTP $HTTP_CODE"
    echo "    Response: $(echo "$RESPONSE" | jq -c . 2>/dev/null || echo "$RESPONSE")"
done
echo ""

echo "================================================================"
echo "  SCENARIO 2 SUMMARY"
echo "================================================================"
echo ""
echo "  Compromised credential: bob (user role)"
echo "  User blast radius:      $USER_ACCESSIBLE of ${#ALL_ENDPOINTS[@]} endpoints"
echo "  Admin blast radius:     $ADMIN_ACCESSIBLE of ${#ALL_ENDPOINTS[@]} endpoints"
echo "  Blast radius reduction: $((ADMIN_ACCESSIBLE - USER_ACCESSIBLE)) fewer endpoints"
echo "  Database reachable:     $DB_REACHABLE"
echo ""
echo "  LESSONS:"
echo "    1. Least privilege WORKS: bob can only reach user-level endpoints"
echo "    2. Without microsegmentation, database is directly reachable"
echo "    3. Role-based access control limits lateral movement through APIs"
echo "    4. Network segmentation is the defense-in-depth layer for service-to-service"
echo ""

# Save results
mkdir -p /var/log/attack
cat > /var/log/attack/scenario-2.log <<EOF
{
    "scenario": "lateral-movement",
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "compromised_user": "bob",
    "compromised_role": "user",
    "user_blast_radius": {"accessible": $USER_ACCESSIBLE, "total": ${#ALL_ENDPOINTS[@]}},
    "admin_blast_radius": {"accessible": $ADMIN_ACCESSIBLE, "total": ${#ALL_ENDPOINTS[@]}},
    "database_reachable": "$DB_REACHABLE"
}
EOF
