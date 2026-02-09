#!/usr/bin/env bash
# record-session.sh - Record an SSH session for audit purposes
#
# Usage: record-session.sh <username> <server> [output-file]
#
# Records the SSH session using the `script` command (available on most Unix systems).
# The recording can be replayed with `scriptreplay` or viewed as text.

set -euo pipefail

USERNAME="${1:?Usage: $0 <username> <server> [output-file]}"
SERVER="${2:?Usage: $0 <username> <server> [output-file]}"
OUTPUT="${3:-/tmp/ssh-session-${USERNAME}-$(date +%Y%m%d-%H%M%S).log}"

echo "==> Recording SSH session"
echo "    User:   ${USERNAME}"
echo "    Server: ${SERVER}"
echo "    Output: ${OUTPUT}"
echo ""
echo "    Type 'exit' to end the session and stop recording."
echo ""

script -q "${OUTPUT}" -c "ssh -i /certs/${USERNAME} \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -o LogLevel=ERROR \
  ${USERNAME}@${SERVER}"

echo ""
echo "==> Session recording saved to: ${OUTPUT}"
echo "    View with: cat ${OUTPUT}"
