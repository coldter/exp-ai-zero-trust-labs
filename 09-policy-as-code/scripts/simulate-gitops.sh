#!/usr/bin/env bash
# =============================================================
# simulate-gitops.sh - Simulate a GitOps policy deployment
# =============================================================
# Demonstrates the workflow:
#   1. "Developer" modifies a policy file
#   2. Tests run automatically (CI)
#   3. Bundle is built and deployed
#   4. OPA picks up the new policy automatically
# =============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"
OPA_URL="${OPA_URL:-http://127.0.0.1:8181}"

echo "=== GitOps Policy Deployment Simulation ==="
echo ""

# Step 1: Show current policy state
echo "STEP 1: Current policy state"
echo "  Testing: Can 'operator' role read documents?"
RESULT=$(curl -sf -X POST "$OPA_URL/v1/data/authz/allow" \
    -d '{"input": {"user": "ops", "role": "operator", "action": "read", "resource": "docs"}}' | jq -r .result)
echo "  Result: ${RESULT:-false} (expected: false - role doesn't exist yet)"
echo ""

# Step 2: "Developer" adds a new role via policy change
echo "STEP 2: Adding 'operator' role to RBAC policy"
echo "  (In real GitOps: developer opens a PR with this change)"

# Back up original policy
cp "$LAB_DIR/policies/rbac.rego" "$LAB_DIR/policies/rbac.rego.bak"

# Add operator role to the policy
sed -i 's/"viewer":    {"read"},/"viewer":    {"read"},\n    "operator":  {"read", "update"},/' \
    "$LAB_DIR/policies/rbac.rego"
echo "  Modified policies/rbac.rego - added operator role"
echo ""

# Step 3: Run tests (CI pipeline)
echo "STEP 3: Running policy tests (CI pipeline)"
docker run --rm \
    -v "$LAB_DIR/policies:/policies" \
    openpolicyagent/opa:0.60.0 test /policies -v 2>&1 | head -20
echo ""

# Step 4: Build and deploy bundle
echo "STEP 4: Building and deploying bundle"
tar czf "$LAB_DIR/bundles/bundle.tar.gz" -C "$LAB_DIR/policies" .
echo "  Bundle deployed"
echo ""

# Step 5: Wait for OPA to pick up the change
echo "STEP 5: Waiting for OPA to fetch new bundle (15s)..."
sleep 16
echo ""

# Step 6: Test the new policy
echo "STEP 6: Testing new policy"
echo "  Can 'operator' role read documents?"
RESULT=$(curl -sf -X POST "$OPA_URL/v1/data/authz/allow" \
    -d '{"input": {"user": "ops", "role": "operator", "action": "read", "resource": "docs"}}' | jq -r .result)
echo "  Result: ${RESULT:-false} (expected: true)"
echo ""

echo "  Can 'operator' role delete documents?"
RESULT=$(curl -sf -X POST "$OPA_URL/v1/data/authz/allow" \
    -d '{"input": {"user": "ops", "role": "operator", "action": "delete", "resource": "docs"}}' | jq -r .result)
echo "  Result: ${RESULT:-false} (expected: false)"
echo ""

# Step 7: Restore original policy
echo "STEP 7: Restoring original policy"
mv "$LAB_DIR/policies/rbac.rego.bak" "$LAB_DIR/policies/rbac.rego"
tar czf "$LAB_DIR/bundles/bundle.tar.gz" -C "$LAB_DIR/policies" .
echo "  Original policy restored and bundle rebuilt"
echo ""

echo "=== GitOps Simulation Complete ==="
echo "  This demonstrated: change -> test -> build -> deploy -> verify"
echo "  No service restarts required. OPA fetched the new bundle automatically."
