#!/usr/bin/env bash
# test-ssh.sh - Test SSH certificate authentication
#
# Usage: test-ssh.sh <username> <server> [command]
#
# Examples:
#   test-ssh.sh alice ssh-server-1
#   test-ssh.sh alice ssh-server-1 "whoami"
#   test-ssh.sh bob ssh-server-2 "hostname"

set -euo pipefail

USERNAME="${1:?Usage: $0 <username> <server> [command]}"
SERVER="${2:?Usage: $0 <username> <server> [command]}"
COMMAND="${3:-whoami}"
CERT_DIR="/certs"

echo "==> Testing SSH connection"
echo "    User:    ${USERNAME}"
echo "    Server:  ${SERVER}"
echo "    Command: ${COMMAND}"
echo ""

# Check if certificate exists
if [ ! -f "${CERT_DIR}/${USERNAME}-cert.pub" ]; then
  echo "ERROR: No certificate found for ${USERNAME}."
  echo "       Run: issue-user-cert.sh ${USERNAME} <principals> <ttl>"
  exit 1
fi

# Show certificate status
echo "==> Certificate info:"
ssh-keygen -L -f "${CERT_DIR}/${USERNAME}-cert.pub" 2>/dev/null | grep -E "(Type|Key ID|Valid|Principals)" || true
echo ""

# Attempt SSH connection
echo "==> Connecting..."
ssh -i "${CERT_DIR}/${USERNAME}" \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -o LogLevel=ERROR \
  "${USERNAME}@${SERVER}" "${COMMAND}"

echo ""
echo "==> Connection successful!"
