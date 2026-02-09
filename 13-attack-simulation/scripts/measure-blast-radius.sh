#!/usr/bin/env bash
# =============================================================================
# Blast Radius Measurement
# =============================================================================
# Quantifies the damage potential of each role level by testing every
# endpoint with tokens of different privilege levels.
#
# Outputs a comparison table showing:
#   - Accessible endpoints per role
#   - Potential data exposure per role
#   - Blast radius reduction ratio (admin vs lower roles)
# =============================================================================
set -euo pipefail

AUTH_URL="http://localhost:8081"
API_URL="http://localhost:8082"

echo "================================================================"
echo "  Blast Radius Measurement"
echo "================================================================"
echo ""

ENDPOINTS=("/api/users" "/api/data" "/api/admin" "/api/export" "/api/audit" "/api/db-check")
ROLES_USERS=("alice:alice-secure-pass-2024:admin" "bob:bob-secure-pass-2024:user" "diana:diana-pass-2024:readonly")

echo "  Endpoints tested: ${#ENDPOINTS[@]}"
echo "  Roles tested: admin, user, readonly"
echo ""

echo "  +-------------------+-----+-----+-------+--------+---------+-----------+"
echo "  | Resource          | admin| user| r/only|  admin  | user    | readonly  |"
echo "  +-------------------+-----+-----+-------+--------+---------+-----------+"

declare -A RESULTS

for entry in "${ROLES_USERS[@]}"; do
    IFS=: read -r username password role <<< "$entry"

    # Get a token for this role
    TOKEN=$(curl -sf -X POST "$AUTH_URL/auth/login" \
        -H "Content-Type: application/json" \
        -d "{\"username\":\"$username\",\"password\":\"$password\"}" | jq -r '.token')

    ACCESSIBLE=0
    for endpoint in "${ENDPOINTS[@]}"; do
        CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
            -H "Authorization: Bearer $TOKEN" \
            "$API_URL$endpoint" 2>/dev/null || echo "000")

        if [ "$CODE" = "200" ]; then
            RESULTS["$role|$endpoint"]="Y"
            ACCESSIBLE=$((ACCESSIBLE + 1))
        else
            RESULTS["$role|$endpoint"]="N"
        fi
    done
    RESULTS["$role|total"]="$ACCESSIBLE"
done

for endpoint in "${ENDPOINTS[@]}"; do
    ep_short=$(echo "$endpoint" | sed 's|/api/||')
    admin_r="${RESULTS[admin|$endpoint]:-N}"
    user_r="${RESULTS[user|$endpoint]:-N}"
    readonly_r="${RESULTS[readonly|$endpoint]:-N}"
    printf "  | %-17s |  %s  |  %s  |   %s   |\n" "$ep_short" "$admin_r" "$user_r" "$readonly_r"
done

echo "  +-------------------+-----+-----+-------+"
echo ""

ADMIN_TOTAL="${RESULTS[admin|total]:-0}"
USER_TOTAL="${RESULTS[user|total]:-0}"
READONLY_TOTAL="${RESULTS[readonly|total]:-0}"

echo "  Summary:"
echo "    Admin blast radius:     $ADMIN_TOTAL of ${#ENDPOINTS[@]} endpoints"
echo "    User blast radius:      $USER_TOTAL of ${#ENDPOINTS[@]} endpoints"
echo "    Readonly blast radius:  $READONLY_TOTAL of ${#ENDPOINTS[@]} endpoints"
echo ""

if [ "$ADMIN_TOTAL" -gt 0 ]; then
    USER_REDUCTION=$(( (ADMIN_TOTAL - USER_TOTAL) * 100 / ADMIN_TOTAL ))
    READONLY_REDUCTION=$(( (ADMIN_TOTAL - READONLY_TOTAL) * 100 / ADMIN_TOTAL ))
    echo "  Blast radius reduction:"
    echo "    User vs Admin:     ${USER_REDUCTION}% fewer endpoints accessible"
    echo "    Readonly vs Admin: ${READONLY_REDUCTION}% fewer endpoints accessible"
fi
echo ""
echo "  The principle of least privilege directly reduces blast radius."
echo "  Every role demotion shrinks what an attacker can reach."
