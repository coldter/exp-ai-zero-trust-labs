#!/usr/bin/env bash
# sshd-entrypoint.sh - Configure and start SSH server with certificate authentication
#
# Environment variables:
#   SERVER_NAME       - hostname for this server (used for host cert principal)
#   ALLOWED_PRINCIPALS - comma-separated list of allowed user principals

set -euo pipefail

SERVER_NAME="${SERVER_NAME:-ssh-server}"
ALLOWED_PRINCIPALS="${ALLOWED_PRINCIPALS:-admin}"
CA_ROOT="/step-ca-data/certs/root_ca.crt"
CA_SSH_HOST_KEY="/step-ca-data/certs/ssh_host_ca_key.pub"
CA_SSH_USER_KEY="/step-ca-data/certs/ssh_user_ca_key.pub"
CA_URL="https://step-ca:9443"
CA_PASSWORD="ssh-ca-password"

echo "==> Configuring SSH server: ${SERVER_NAME}"

# Wait for step-ca data to be available
echo "==> Waiting for CA SSH keys..."
for i in $(seq 1 60); do
  if [ -f "${CA_SSH_USER_KEY}" ] && [ -f "${CA_SSH_HOST_KEY}" ]; then
    echo "    CA SSH keys found."
    break
  fi
  if [ "$i" -eq 60 ]; then
    echo "ERROR: Timed out waiting for CA SSH keys"
    exit 1
  fi
  sleep 2
done

# Copy the CA's SSH user public key (used to verify user certificates)
cp "${CA_SSH_USER_KEY}" /etc/ssh/ssh_user_ca_key.pub

# Issue a host certificate for this server
echo "==> Issuing host certificate for ${SERVER_NAME}..."
step ssh certificate "${SERVER_NAME}" /etc/ssh/ssh_host_ecdsa_key.pub \
  --host \
  --sign \
  --provisioner-password-file=<(echo -n "${CA_PASSWORD}") \
  --ca-url="${CA_URL}" \
  --root="${CA_ROOT}" \
  --principal "${SERVER_NAME}" \
  --principal "$(hostname)" \
  --principal "$(hostname -i 2>/dev/null || echo localhost)" \
  --force \
  --insecure --no-password \
  2>/dev/null || echo "WARNING: Could not issue host cert via step. Using manual approach."

# If step ssh certificate didn't work, the server still functions with user cert auth
# The host cert is for eliminating TOFU on the client side

# Create principal files for each allowed principal
echo "==> Setting up allowed principals: ${ALLOWED_PRINCIPALS}"
IFS=',' read -ra PRINCIPALS <<< "${ALLOWED_PRINCIPALS}"
for principal in "${PRINCIPALS[@]}"; do
  principal=$(echo "${principal}" | tr -d ' ')
  # Create a system user for this principal if it doesn't exist
  if ! id "${principal}" &>/dev/null; then
    adduser -D -s /bin/bash "${principal}"
    echo "${principal}:${principal}" | chpasswd
  fi
  # Create authorized principals file
  echo "${principal}" > "/etc/ssh/auth_principals/${principal}"
  echo "    Principal '${principal}' configured"
done

# Also create alice and bob users mapped to their principals
for user in alice bob charlie; do
  if ! id "${user}" &>/dev/null; then
    adduser -D -s /bin/bash "${user}"
    echo "${user}:${user}" | chpasswd
  fi
done

# Map users to principals (alice -> admin,developer; bob -> developer; charlie -> contractor)
echo "admin" > /etc/ssh/auth_principals/alice
echo "developer" >> /etc/ssh/auth_principals/alice
echo "developer" > /etc/ssh/auth_principals/bob
echo "contractor" > /etc/ssh/auth_principals/charlie

# Configure sshd for certificate authentication
cat > /etc/ssh/sshd_config << 'SSHD_CONFIG'
# Zero-Trust SSH Configuration
# Certificate-based authentication only

Port 22
ListenAddress 0.0.0.0

# Host certificate (proves server identity to clients)
HostKey /etc/ssh/ssh_host_ecdsa_key
HostCertificate /etc/ssh/ssh_host_ecdsa_key-cert.pub

# Trust the CA for user certificates
TrustedUserCAKeys /etc/ssh/ssh_user_ca_key.pub

# Map user certificates to system users via principals
AuthorizedPrincipalsFile /etc/ssh/auth_principals/%u

# Disable password authentication (cert-only)
PasswordAuthentication no
ChallengeResponseAuthentication no
PubkeyAuthentication yes

# Disable root login
PermitRootLogin no

# Logging for audit
LogLevel VERBOSE
SyslogFacility AUTH

# Session settings
MaxAuthTries 3
LoginGraceTime 30

# Keep alive
ClientAliveInterval 60
ClientAliveCountMax 3

# Allow forwarding (for demo purposes)
AllowTcpForwarding yes
X11Forwarding no
SSHD_CONFIG

# Only use host cert if it was successfully created
if [ ! -f /etc/ssh/ssh_host_ecdsa_key-cert.pub ]; then
  sed -i '/HostCertificate/d' /etc/ssh/sshd_config
  echo "WARNING: No host certificate. TOFU will be required."
fi

echo "==> Starting SSH server (${SERVER_NAME})..."
exec /usr/sbin/sshd -D -e
