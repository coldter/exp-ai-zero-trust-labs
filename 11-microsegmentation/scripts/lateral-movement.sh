#!/usr/bin/env bash
# =============================================================
# lateral-movement.sh - Demonstrate lateral movement attack
# =============================================================
# Usage: lateral-movement.sh [flat|segmented]
#
# From the "attacker" container, tries to reach every service.
# In flat mode: everything is reachable (bad!)
# In segmented mode: only frontend is reachable (good!)
# =============================================================

set -euo pipefail

MODE="${1:-flat}"
SERVICES=("frontend:80" "api-gateway:8080" "user-service:8081" "payment-service:8082" "database:5432")
REACHABLE=0
TOTAL=${#SERVICES[@]}

echo "============================================================"
echo "  LATERAL MOVEMENT ATTACK SIMULATION"
echo "  Mode: $MODE network"
echo "============================================================"
echo ""
echo "Scenario: The attacker has compromised a container on the network."
echo "Goal: Reach as many services as possible (lateral movement)."
echo ""

for service_port in "${SERVICES[@]}"; do
    SERVICE="${service_port%%:*}"
    PORT="${service_port##*:}"

    printf "  Trying %-20s ... " "$SERVICE:$PORT"

    # Use ncat to test TCP connectivity with a short timeout
    if docker exec seg-attacker sh -c "nc -z -w 2 $SERVICE $PORT" 2>/dev/null; then
        echo "REACHABLE"
        REACHABLE=$((REACHABLE + 1))

        # If reachable, try to get data
        case "$SERVICE" in
            frontend)
                DATA=$(docker exec seg-attacker sh -c "curl -sf http://frontend:80/health 2>/dev/null" || echo "")
                [ -n "$DATA" ] && echo "    -> Data: $DATA"
                ;;
            api-gateway)
                DATA=$(docker exec seg-attacker sh -c "curl -sf http://api-gateway:8080/health 2>/dev/null" || echo "")
                [ -n "$DATA" ] && echo "    -> Data: $DATA"
                ;;
            user-service)
                DATA=$(docker exec seg-attacker sh -c "curl -sf http://user-service:8081/ 2>/dev/null" || echo "")
                [ -n "$DATA" ] && echo "    -> STOLEN: User data exposed!"
                ;;
            payment-service)
                DATA=$(docker exec seg-attacker sh -c "curl -sf http://payment-service:8082/ 2>/dev/null" || echo "")
                [ -n "$DATA" ] && echo "    -> STOLEN: Payment/credit card data exposed!"
                ;;
            database)
                echo "    -> DATABASE PORT OPEN: Attacker could dump all tables!"
                ;;
        esac
    else
        echo "BLOCKED"
    fi
done

echo ""
echo "============================================================"
echo "  RESULTS"
echo "============================================================"
PERCENTAGE=$((REACHABLE * 100 / TOTAL))
echo "  Services reachable: $REACHABLE / $TOTAL ($PERCENTAGE%)"
echo "  Blast radius: $PERCENTAGE%"
echo ""

if [ "$MODE" = "flat" ]; then
    echo "  VERDICT: INSECURE -- attacker has full lateral movement!"
    echo "  All services are exposed. This is the danger of flat networks."
else
    echo "  VERDICT: CONTAINED -- microsegmentation limits blast radius!"
    echo "  The attacker can only reach services in their network zone."
fi
echo "============================================================"
