#!/usr/bin/env bash
# issue-host-cert.sh - Issue an SSH host certificate
#
# Usage: issue-host-cert.sh <hostname> <principal> [ttl]
#
# Examples:
#   issue-host-cert.sh ssh-server-1 web-prod
#   issue-host-cert.sh ssh-server-2 db-staging 24h

set -euo pipefail

HOSTNAME="${1:?Usage: $0 <hostname> <principal> [ttl]}"
PRINCIPAL="${2:?Usage: $0 <hostname> <principal> [ttl]}"
TTL="${3:-24h}"

CA_ROOT="/step-ca-data/certs/root_ca.crt"
CA_URL="https://step-ca:9443"
CA_PASSWORD="ssh-ca-password"

echo "==> Issuing SSH host certificate"
echo "    Hostname:  ${HOSTNAME}"
echo "    Principal: ${PRINCIPAL}"
echo "    TTL:       ${TTL}"

# Get the host's public key
HOST_PUBKEY="/tmp/${HOSTNAME}_host_key.pub"

# Copy the host key from the target server
ssh-keygen -t ecdsa -b 256 -f "/tmp/${HOSTNAME}_host_key" -N "" -q 2>/dev/null <<< y || true

# Sign the host key
step ssh certificate "${PRINCIPAL}" "${HOST_PUBKEY}" \
  --host \
  --sign \
  --provisioner-password-file=<(echo -n "${CA_PASSWORD}") \
  --ca-url="${CA_URL}" \
  --root="${CA_ROOT}" \
  --principal "${PRINCIPAL}" \
  --principal "${HOSTNAME}" \
  --not-after="${TTL}" \
  --force \
  --insecure --no-password \
  2>/dev/null

CERT_FILE="/tmp/${HOSTNAME}_host_key-cert.pub"
if [ -f "${CERT_FILE}" ]; then
  echo ""
  echo "==> Host certificate issued successfully!"
  echo ""
  echo "==> Certificate details:"
  ssh-keygen -L -f "${CERT_FILE}"
else
  echo "ERROR: Host certificate file not found"
  exit 1
fi
