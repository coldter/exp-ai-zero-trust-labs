#!/usr/bin/env bash
# =============================================================
# deploy-bundle.sh - Build and deploy a policy bundle
# =============================================================
# Packages all .rego files into a tarball and places it where
# the bundle server (Nginx) can serve it.
# =============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"

echo "=== Building Policy Bundle ==="

# Run tests first (fail fast)
echo "Running policy tests..."
docker run --rm \
    -v "$LAB_DIR/policies:/policies" \
    openpolicyagent/opa:0.60.0 test /policies -v || {
    echo "ERROR: Policy tests failed! Fix tests before deploying."
    exit 1
}

# Build the bundle
echo ""
echo "Building bundle..."
mkdir -p "$LAB_DIR/bundles"
tar czf "$LAB_DIR/bundles/bundle.tar.gz" -C "$LAB_DIR/policies" .
echo "Bundle created: bundles/bundle.tar.gz"

# OPA will pick up the new bundle on its next polling cycle
echo ""
echo "Bundle deployed. OPA will fetch it within ~15 seconds."
echo "Check OPA logs: docker compose logs -f opa"
