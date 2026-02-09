#!/bin/sh
# issue-certs.sh -- Bootstrap certificates for the mTLS demo
#
# This script runs inside the cert-manager container after step-ca
# is healthy. It issues:
#   1. A server certificate for the nginx server (SAN: server)
#   2. A client certificate for the nginx client (SAN: client)
#
# Both certs are short-lived (24h) to demonstrate the zero-trust
# principle of short-lived credentials.

set -e

CA_URL="${CA_URL:-https://step-ca:9000}"
CA_ROOT="/home/step/certs/root_ca.crt"
CERT_DIR="/certs"
PASSWORD_FILE="/home/step/secrets/password"

echo "==> Waiting for CA root cert..."
until [ -f "$CA_ROOT" ]; do
  sleep 1
done

echo "==> CA root certificate found."
echo "==> CA URL: ${CA_URL}"

# Copy root CA cert so other containers can verify certificates
cp "$CA_ROOT" "${CERT_DIR}/root_ca.crt"
echo "==> Root CA certificate copied to ${CERT_DIR}/root_ca.crt"

# --- Issue server certificate ---
echo "==> Issuing server certificate (SAN: server, localhost)..."
step ca certificate \
  "server" \
  "${CERT_DIR}/server.crt" \
  "${CERT_DIR}/server.key" \
  --provisioner admin \
  --provisioner-password-file "$PASSWORD_FILE" \
  --ca-url "$CA_URL" \
  --root "$CA_ROOT" \
  --san "server" \
  --san "localhost" \
  --san "mtls-server" \
  --not-after 24h \
  --force

echo "==> Server certificate issued."

# --- Issue client certificate ---
echo "==> Issuing client certificate (SAN: client)..."
step ca certificate \
  "client" \
  "${CERT_DIR}/client.crt" \
  "${CERT_DIR}/client.key" \
  --provisioner admin \
  --provisioner-password-file "$PASSWORD_FILE" \
  --ca-url "$CA_URL" \
  --root "$CA_ROOT" \
  --san "client" \
  --san "mtls-client" \
  --not-after 24h \
  --force

echo "==> Client certificate issued."

# --- Set permissions so nginx can read the certs ---
chmod 644 "${CERT_DIR}"/*.crt
chmod 644 "${CERT_DIR}"/*.key

echo ""
echo "==> All certificates issued successfully!"
echo "    Server cert : ${CERT_DIR}/server.crt"
echo "    Server key  : ${CERT_DIR}/server.key"
echo "    Client cert : ${CERT_DIR}/client.crt"
echo "    Client key  : ${CERT_DIR}/client.key"
echo "    Root CA     : ${CERT_DIR}/root_ca.crt"
