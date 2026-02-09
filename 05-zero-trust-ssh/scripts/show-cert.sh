#!/usr/bin/env bash
# show-cert.sh - Display details of an SSH certificate
#
# Usage: show-cert.sh <cert-file>
#   or:  show-cert.sh <username>  (looks in /certs/<username>-cert.pub)

set -euo pipefail

INPUT="${1:?Usage: $0 <cert-file-or-username>}"

# If input is a username, construct the cert path
if [ ! -f "${INPUT}" ]; then
  CERT_FILE="/certs/${INPUT}-cert.pub"
else
  CERT_FILE="${INPUT}"
fi

if [ ! -f "${CERT_FILE}" ]; then
  echo "ERROR: Certificate not found: ${CERT_FILE}"
  exit 1
fi

echo "==> SSH Certificate: ${CERT_FILE}"
echo ""
ssh-keygen -L -f "${CERT_FILE}"
