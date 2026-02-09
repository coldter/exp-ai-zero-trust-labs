#!/usr/bin/env bash
# =============================================================================
# Detection Check
# =============================================================================
# Analyzes logs for attack indicators that should have triggered alerts.
# Useful for verifying that your monitoring would catch these patterns.
# =============================================================================
set -euo pipefail

echo "================================================================"
echo "  Detection Check -- Analyzing logs for attack signals"
echo "================================================================"
echo ""

# Check for brute force signals
echo "--- Brute Force Indicators ---"
FAILURES=$(docker exec zt-log-collector sh -c 'cat /var/log/auth/auth.log 2>/dev/null | grep "auth_failure" | wc -l' 2>/dev/null || echo "0")
echo "  Total failed logins: $FAILURES"

if [ "$FAILURES" -gt 20 ]; then
    echo "  [ALERT] Brute force signal: $FAILURES failures exceeds threshold of 20"
else
    echo "  [OK] Below brute force threshold"
fi
echo ""

# Check for token-related anomalies
echo "--- Token Anomalies ---"
TOKEN_VALIDATIONS=$(docker exec zt-log-collector sh -c 'cat /var/log/auth/auth.log 2>/dev/null | grep "token_validated" | wc -l' 2>/dev/null || echo "0")
TOKEN_REVOCATIONS=$(docker exec zt-log-collector sh -c 'cat /var/log/auth/auth.log 2>/dev/null | grep "token_revoked" | wc -l' 2>/dev/null || echo "0")
echo "  Token validations: $TOKEN_VALIDATIONS"
echo "  Token revocations: $TOKEN_REVOCATIONS"
echo ""

# Check for access denied spikes
echo "--- Access Denied Patterns ---"
DENIALS=$(docker exec zt-log-collector sh -c 'cat /var/log/api/api.log 2>/dev/null | grep "access_denied" | wc -l' 2>/dev/null || echo "0")
echo "  Total access denials: $DENIALS"

if [ "$DENIALS" -gt 5 ]; then
    echo "  [ALERT] Unusual number of access denials -- possible enumeration"
else
    echo "  [OK] Normal denial count"
fi
echo ""

# Check for data export events
echo "--- Sensitive Operations ---"
EXPORTS=$(docker exec zt-log-collector sh -c 'cat /var/log/api/api.log 2>/dev/null | grep "data_export" | wc -l' 2>/dev/null || echo "0")
echo "  Data exports: $EXPORTS"

if [ "$EXPORTS" -gt 0 ]; then
    echo "  [ALERT] Data exports detected -- verify these were authorized"
fi
echo ""
echo "  Run 'make reconstruct-timeline' for the full event timeline."
