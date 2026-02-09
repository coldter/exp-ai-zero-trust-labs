#!/usr/bin/env bash
# =============================================================
# blast-radius-report.sh - Compare blast radius before/after
# =============================================================
# Generates a visual comparison of attack surface in flat vs
# segmented network configurations.
# =============================================================

set -euo pipefail

echo "============================================================"
echo "           BLAST RADIUS COMPARISON REPORT"
echo "============================================================"
echo ""

# ---------------------------------------------------------------
# Connectivity matrix helper
# ---------------------------------------------------------------
print_matrix() {
    local mode="$1"
    echo "  Network Mode: $mode"
    echo ""
    echo "  FROM \\ TO          | frontend | gateway | user-svc | payment | database"
    echo "  --------------------|----------|---------|----------|---------|--------"

    if [ "$mode" = "FLAT" ]; then
        echo "  attacker            |    OK    |   OK    |    OK    |   OK    |   OK"
        echo "  frontend            |    --    |   OK    |    OK    |   OK    |   OK"
        echo "  api-gateway         |    OK    |   --    |    OK    |   OK    |   OK"
        echo "  user-service        |    OK    |   OK    |    --    |   OK    |   OK"
        echo "  payment-service     |    OK    |   OK    |    OK    |   --    |   OK"
        echo "  database            |    OK    |   OK    |    OK    |   OK    |   --"
    else
        echo "  attacker            |    OK    |   --    |    --    |   --    |   --"
        echo "  frontend            |    --    |   OK    |    --    |   --    |   --"
        echo "  api-gateway         |    --    |   --    |    OK    |   OK    |   --"
        echo "  user-service        |    --    |   --    |    --    |   --    |   OK"
        echo "  payment-service     |    --    |   --    |    --    |   --    |   OK"
        echo "  database            |    --    |   --    |    --    |   --    |   --"
    fi
    echo ""
}

# ---------------------------------------------------------------
# Flat network analysis
# ---------------------------------------------------------------
echo ">>> BEFORE: Flat Network"
echo ""
print_matrix "FLAT"
echo "  Blast radius from attacker:         5/5 services = 100%"
echo "  Blast radius from api-gateway:      4/4 services = 100%"
echo "  Blast radius from user-service:     4/4 services = 100%"
echo "  Total reachable paths:              30 (every service to every service)"
echo ""

# ---------------------------------------------------------------
# Segmented network analysis
# ---------------------------------------------------------------
echo ">>> AFTER: Segmented Network"
echo ""
print_matrix "SEGMENTED"
echo "  Blast radius from attacker:         1/5 services = 20%"
echo "  Blast radius from api-gateway:      2/4 services = 50%"
echo "  Blast radius from user-service:     1/4 services = 25%"
echo "  Total reachable paths:              6  (only authorized paths)"
echo ""

# ---------------------------------------------------------------
# Summary
# ---------------------------------------------------------------
echo "============================================================"
echo "  SUMMARY"
echo "============================================================"
echo ""
echo "  Metric                    | Flat    | Segmented | Improvement"
echo "  --------------------------|---------|-----------|------------"
echo "  Attacker blast radius     | 100%    | 20%       | 80% reduction"
echo "  Total reachable paths     | 30      | 6         | 80% reduction"
echo "  Database directly exposed | YES     | NO        | Eliminated"
echo "  Payment data exposed      | YES     | NO        | Eliminated"
echo "  Lateral movement possible | YES     | LIMITED   | Contained"
echo ""
echo "  Key insight: Microsegmentation reduced the attacker's blast"
echo "  radius by 80%, preventing access to the database and payment"
echo "  service entirely."
echo "============================================================"
