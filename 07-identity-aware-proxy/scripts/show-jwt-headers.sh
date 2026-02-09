#!/usr/bin/env bash
# show-jwt-headers.sh -- Decode and display the Pomerium JWT assertion
#
# Usage: Pass a JWT token string as the first argument, or pipe it in.
# Example:
#   ./show-jwt-headers.sh "eyJhbGci..."
#   echo "eyJhbGci..." | ./show-jwt-headers.sh

set -euo pipefail

JWT="${1:-$(cat -)}"

if [ -z "$JWT" ]; then
  echo "Usage: $0 <jwt-token>"
  echo "  or:  echo <jwt-token> | $0"
  exit 1
fi

echo "=== JWT Header ==="
echo "$JWT" | cut -d. -f1 | base64 -d 2>/dev/null | jq . 2>/dev/null || echo "(could not decode header)"
echo ""

echo "=== JWT Payload ==="
PAYLOAD=$(echo "$JWT" | cut -d. -f2)
# Add base64 padding
PAD=$((4 - ${#PAYLOAD} % 4))
if [ "$PAD" -lt 4 ]; then
  PAYLOAD="${PAYLOAD}$(printf '%0.s=' $(seq 1 $PAD))"
fi
echo "$PAYLOAD" | base64 -d 2>/dev/null | jq . 2>/dev/null || echo "(could not decode payload)"
echo ""

echo "=== JWT Signature ==="
echo "(signature present, not displayed)"
