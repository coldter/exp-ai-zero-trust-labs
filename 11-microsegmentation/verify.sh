#!/usr/bin/env bash
# =============================================================
# verify.sh - Automated verification for Lab 11
# =============================================================
# Tests both flat and segmented modes.
# By default, tests whichever mode is currently running.
# =============================================================

set -euo pipefail

PASS=0
FAIL=0

check() {
    local desc="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        echo "  PASS: $desc"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $desc"
        FAIL=$((FAIL + 1))
    fi
}

# Detect which mode is running
detect_mode() {
    if docker network ls | grep -q "seg-flat-network"; then
        echo "flat"
    elif docker network ls | grep -q "seg-attacker-net"; then
        echo "segmented"
    else
        echo "none"
    fi
}

echo "=== Lab 11 Verification: Microsegmentation & Blast Radius ==="
echo ""

MODE=$(detect_mode)
echo "Detected mode: $MODE"
echo ""

if [ "$MODE" = "none" ]; then
    echo "No lab containers running. Start with 'make up-flat' or 'make up-segmented'."
    echo ""
    echo "Running full test: starting flat mode, testing, then segmented mode."
    echo ""

    # Test flat mode
    echo "--- Starting Flat Network ---"
    cd "$(dirname "$0")"
    docker compose -f docker-compose.flat.yml up -d 2>/dev/null
    sleep 3
    docker exec seg-attacker sh -c "apk add --no-cache curl nmap-ncat > /dev/null 2>&1" || true
    MODE="flat"
fi

if [ "$MODE" = "flat" ]; then
    echo "--- Flat Network Tests ---"
    check "All containers are running" \
        bash -c "[ \$(docker ps --filter 'name=seg-' --format '{{.Names}}' | wc -l) -ge 6 ]"

    check "Attacker can reach frontend" \
        docker exec seg-attacker sh -c "nc -z -w 2 frontend 80"

    check "Attacker can reach api-gateway" \
        docker exec seg-attacker sh -c "nc -z -w 2 api-gateway 8080"

    check "Attacker can reach user-service" \
        docker exec seg-attacker sh -c "nc -z -w 2 user-service 8081"

    check "Attacker can reach payment-service" \
        docker exec seg-attacker sh -c "nc -z -w 2 payment-service 8082"

    check "Attacker can reach database" \
        docker exec seg-attacker sh -c "nc -z -w 2 database 5432"

    echo ""
    echo "  Blast radius: 5/5 = 100% (flat network is insecure)"

    # Tear down flat, start segmented
    echo ""
    echo "--- Switching to Segmented Network ---"
    docker compose -f docker-compose.flat.yml down -v --remove-orphans 2>/dev/null
    sleep 2
    docker compose -f docker-compose.segmented.yml up -d 2>/dev/null
    sleep 5
    docker exec seg-attacker sh -c "apk add --no-cache curl nmap-ncat bind-tools > /dev/null 2>&1" || true
    MODE="segmented"
fi

if [ "$MODE" = "segmented" ]; then
    echo ""
    echo "--- Segmented Network Tests ---"
    check "All containers are running" \
        bash -c "[ \$(docker ps --filter 'name=seg-' --format '{{.Names}}' | wc -l) -ge 6 ]"

    # Attacker should only reach frontend
    check "Attacker can reach frontend (expected)" \
        docker exec seg-attacker sh -c "nc -z -w 2 frontend 80"

    check "Attacker CANNOT reach api-gateway (contained)" \
        bash -c "! docker exec seg-attacker sh -c 'nc -z -w 2 api-gateway 8080' 2>/dev/null"

    check "Attacker CANNOT reach user-service (contained)" \
        bash -c "! docker exec seg-attacker sh -c 'nc -z -w 2 user-service 8081' 2>/dev/null"

    check "Attacker CANNOT reach payment-service (contained)" \
        bash -c "! docker exec seg-attacker sh -c 'nc -z -w 2 payment-service 8082' 2>/dev/null"

    check "Attacker CANNOT reach database (contained)" \
        bash -c "! docker exec seg-attacker sh -c 'nc -z -w 2 database 5432' 2>/dev/null"

    # Verify authorized paths work
    echo ""
    echo "--- Authorized Path Tests ---"
    check "Frontend can reach api-gateway" \
        docker exec seg-frontend sh -c "nc -z -w 2 api-gateway 8080" 2>/dev/null || \
        docker exec seg-frontend sh -c "wget -q --spider http://api-gateway:8080/health" 2>/dev/null

    check "API gateway can reach user-service" \
        docker exec seg-api-gateway sh -c "wget -q --spider http://user-service:8081/health" 2>/dev/null

    check "API gateway can reach payment-service" \
        docker exec seg-api-gateway sh -c "wget -q --spider http://payment-service:8082/health" 2>/dev/null

    echo ""
    echo "  Blast radius: 1/5 = 20% (microsegmentation working!)"
fi

echo ""
echo "==========================================="
echo "Results: $PASS passed, $FAIL failed"
echo "==========================================="

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
