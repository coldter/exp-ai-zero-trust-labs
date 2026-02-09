#!/usr/bin/env bash
# =============================================================
# visualize-network.sh - Show network connectivity matrix
# =============================================================
# Tests actual connectivity between all containers and displays
# the results as an ASCII matrix.
# =============================================================

set -euo pipefail

CONTAINERS=("seg-attacker" "seg-frontend" "seg-api-gateway" "seg-user-service" "seg-payment-service" "seg-database")
SERVICES=("frontend:80" "api-gateway:8080" "user-service:8081" "payment-service:8082" "database:5432")
NAMES=("frontend" "gateway" "user-svc" "payment" "database")

echo "=== Live Network Connectivity Matrix ==="
echo ""
echo "(Testing actual TCP connectivity between containers)"
echo ""

# Header
printf "  %-20s |" "FROM \\ TO"
for name in "${NAMES[@]}"; do
    printf " %-8s |" "$name"
done
echo ""
printf "  %-20s-+" "--------------------"
for name in "${NAMES[@]}"; do
    printf "----------+"
done
echo ""

# Test each pair
for from_container in "${CONTAINERS[@]}"; do
    from_name="${from_container#seg-}"
    printf "  %-20s |" "$from_name"

    for service_port in "${SERVICES[@]}"; do
        SERVICE="${service_port%%:*}"
        PORT="${service_port##*:}"

        if [ "$from_name" = "$SERVICE" ]; then
            printf " %-8s |" "  self"
        elif docker exec "$from_container" sh -c "nc -z -w 1 $SERVICE $PORT" 2>/dev/null; then
            printf " %-8s |" "  OK"
        else
            printf " %-8s |" "  --"
        fi
    done
    echo ""
done

echo ""
echo "Legend: OK = reachable, -- = blocked, self = same container"
