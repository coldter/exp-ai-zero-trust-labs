#!/usr/bin/env bash
# decode-token.sh - Decode and pretty-print a JWT token
#
# Usage:
#   ./scripts/decode-token.sh <token>
#   echo "<token>" | ./scripts/decode-token.sh

set -euo pipefail

# Read token from argument or stdin
if [ $# -ge 1 ]; then
  TOKEN="$1"
else
  TOKEN=$(cat)
fi

TOKEN=$(echo -n "${TOKEN}" | tr -d '[:space:]')

if [ -z "${TOKEN}" ]; then
  echo "ERROR: No token provided."
  echo "Usage: $0 <jwt-token>"
  echo "   or: echo <jwt-token> | $0"
  exit 1
fi

# Split JWT into parts
IFS='.' read -r HEADER PAYLOAD SIGNATURE <<< "${TOKEN}"

# Helper to base64url decode (add padding as needed)
b64url_decode() {
  local data="$1"
  local pad=$(( 4 - ${#data} % 4 ))
  if [ $pad -ne 4 ]; then
    data="${data}$(printf '=%.0s' $(seq 1 $pad))"
  fi
  echo -n "${data}" | tr '_-' '/+' | base64 -d 2>/dev/null || echo -n "${data}" | tr '_-' '/+' | base64 -D 2>/dev/null
}

echo "=== JWT Header ==="
b64url_decode "${HEADER}" | jq .

echo ""
echo "=== JWT Payload ==="
DECODED_PAYLOAD=$(b64url_decode "${PAYLOAD}")
echo "${DECODED_PAYLOAD}" | jq .

echo ""
echo "=== Token Info ==="
EXP=$(echo "${DECODED_PAYLOAD}" | jq -r '.exp // empty')
IAT=$(echo "${DECODED_PAYLOAD}" | jq -r '.iat // empty')
if [ -n "${EXP}" ] && [ -n "${IAT}" ]; then
  LIFETIME=$((EXP - IAT))
  echo "  Issued at:  $(date -d @${IAT} 2>/dev/null || date -r ${IAT} 2>/dev/null || echo ${IAT})"
  echo "  Expires at: $(date -d @${EXP} 2>/dev/null || date -r ${EXP} 2>/dev/null || echo ${EXP})"
  echo "  Lifetime:   ${LIFETIME} seconds"
  NOW=$(date +%s)
  if [ "${NOW}" -gt "${EXP}" ]; then
    echo "  Status:     EXPIRED (expired $((NOW - EXP)) seconds ago)"
  else
    echo "  Status:     VALID (expires in $((EXP - NOW)) seconds)"
  fi
fi

echo ""
echo "=== Signature (base64url) ==="
echo "${SIGNATURE}"
