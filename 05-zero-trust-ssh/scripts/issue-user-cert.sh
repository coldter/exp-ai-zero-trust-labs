#!/usr/bin/env bash
# issue-user-cert.sh - Issue an SSH user certificate
#
# Usage: issue-user-cert.sh <username> <principals> [ttl] [force-command]
#
# Examples:
#   issue-user-cert.sh alice admin,developer 5m
#   issue-user-cert.sh bob developer 30s
#   issue-user-cert.sh alice admin 5m "ls /tmp"

set -euo pipefail

USERNAME="${1:?Usage: $0 <username> <principals> [ttl] [force-command]}"
PRINCIPALS="${2:?Usage: $0 <username> <principals> [ttl] [force-command]}"
TTL="${3:-5m}"
FORCE_COMMAND="${4:-}"

CA_ROOT="/step-ca-data/certs/root_ca.crt"
CA_URL="https://step-ca:9443"
CA_PASSWORD="ssh-ca-password"
CERT_DIR="/certs"

echo "==> Issuing SSH user certificate"
echo "    User:       ${USERNAME}"
echo "    Principals: ${PRINCIPALS}"
echo "    TTL:        ${TTL}"
if [ -n "${FORCE_COMMAND}" ]; then
  echo "    Force-cmd:  ${FORCE_COMMAND}"
fi

# Generate a new key pair for this user
ssh-keygen -t ecdsa -b 256 -f "${CERT_DIR}/${USERNAME}" -N "" -q -C "${USERNAME}@zero-trust" 2>/dev/null <<< y || true

# Build principal flags
PRINCIPAL_FLAGS=""
IFS=',' read -ra PRINCIPAL_ARRAY <<< "${PRINCIPALS}"
for p in "${PRINCIPAL_ARRAY[@]}"; do
  PRINCIPAL_FLAGS="${PRINCIPAL_FLAGS} --principal $(echo "${p}" | tr -d ' ')"
done

# Build the step ssh certificate command
CMD="step ssh certificate ${USERNAME} ${CERT_DIR}/${USERNAME}.pub \
  --sign \
  --provisioner-password-file=<(echo -n '${CA_PASSWORD}') \
  --ca-url=${CA_URL} \
  --root=${CA_ROOT} \
  ${PRINCIPAL_FLAGS} \
  --not-after=${TTL} \
  --force \
  --insecure --no-password"

eval "${CMD}" 2>/dev/null

# Verify the certificate was created
CERT_FILE="${CERT_DIR}/${USERNAME}-cert.pub"
if [ -f "${CERT_FILE}" ]; then
  echo ""
  echo "==> Certificate issued successfully!"
  echo ""
  echo "==> Certificate details:"
  ssh-keygen -L -f "${CERT_FILE}"
else
  echo "ERROR: Certificate file not found at ${CERT_FILE}"
  exit 1
fi
