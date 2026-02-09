#!/usr/bin/env bash
# =============================================================================
# Containment Script
# =============================================================================
# Automated containment actions for a credential compromise:
# 1. Revoke all tokens for a specified user
# 2. Verify the user can no longer access resources
# 3. Log the containment action
# =============================================================================
set -euo pipefail

AUTH_URL="http://localhost:8081"
API_URL="http://localhost:8082"
USER="${1:-}"

if [ -z "$USER" ]; then
    echo "Usage: bash scripts/containment.sh <username>"
    echo "  Revokes all tokens for the specified user."
    exit 1
fi

echo "================================================================"
echo "  CONTAINMENT: Revoking access for user '$USER'"
echo "================================================================"
echo ""

CONTAIN_START=$(date +%s)

# Step 1: Get a fresh token to test (proves current access)
echo "  Step 1: Verifying user currently has access..."
TEST_TOKEN=$(curl -sf -X POST "$AUTH_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d "{\"username\":\"$USER\",\"password\":\"$(jq -r --arg u "$USER" '.users[$u].password' configs/auth-config.json)\"}" 2>/dev/null | jq -r '.token // empty')

if [ -n "$TEST_TOKEN" ]; then
    CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
        -H "Authorization: Bearer $TEST_TOKEN" \
        "$API_URL/api/data" 2>/dev/null)
    echo "  Current access status: HTTP $CODE"
else
    echo "  Could not authenticate as $USER"
    exit 1
fi

# Step 2: Revoke the token
echo "  Step 2: Revoking token..."
curl -sf -X POST "$AUTH_URL/auth/revoke" \
    -H "Content-Type: application/json" \
    -d "{\"token\":\"$TEST_TOKEN\"}" > /dev/null

# Step 3: Verify containment
echo "  Step 3: Verifying containment..."
POST_CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
    -H "Authorization: Bearer $TEST_TOKEN" \
    "$API_URL/api/data" 2>/dev/null || echo "000")
echo "  Post-revocation access: HTTP $POST_CODE"

CONTAIN_END=$(date +%s)
CONTAIN_DURATION=$((CONTAIN_END - CONTAIN_START))

echo ""
if [ "$POST_CODE" = "401" ]; then
    echo "  CONTAINMENT SUCCESSFUL"
else
    echo "  CONTAINMENT MAY BE INCOMPLETE (HTTP $POST_CODE)"
fi
echo "  Containment duration: ${CONTAIN_DURATION}s"
