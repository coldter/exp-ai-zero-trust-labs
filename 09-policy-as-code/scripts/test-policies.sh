#!/usr/bin/env bash
# =============================================================
# test-policies.sh - Run OPA policy tests
# =============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"

echo "=== Running OPA Policy Tests ==="
echo ""

docker run --rm \
    -v "$LAB_DIR/policies:/policies" \
    openpolicyagent/opa:0.60.0 test /policies -v

echo ""
echo "All policy tests passed!"
