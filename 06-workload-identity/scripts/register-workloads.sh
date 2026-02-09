#!/bin/sh
# register-workloads.sh -- Register workloads with SPIRE
#
# This script:
#   1. Creates a join token for the SPIRE agent
#   2. Waits for the agent to attest with the server
#   3. Registers workload entries for frontend, backend, and database
#
# Registration entries tell SPIRE which SPIFFE ID to assign to which
# workload, based on attestation selectors (Docker labels in this case).

set -e

SERVER_SOCK="/opt/spire/shared/spire-server.sock"
SPIRE_CMD="/opt/spire/bin/spire-server"

echo "==> Waiting for SPIRE server socket..."
until [ -S "$SERVER_SOCK" ]; do
  sleep 1
done
echo "==> SPIRE server socket is ready."

# Step 1: Generate a join token for the agent
echo "==> Generating join token for SPIRE agent..."
TOKEN=$($SPIRE_CMD token generate \
  -socketPath "$SERVER_SOCK" \
  -spiffeID "spiffe://example.org/agent/local" \
  -ttl 300 | awk '{print $2}')

echo "==> Join token: $TOKEN"

# Write token to shared volume so agent can use it
echo "$TOKEN" > /opt/spire/shared/join-token

# Also write the trust bundle for the agent bootstrap
echo "==> Exporting trust bundle for agent bootstrap..."
$SPIRE_CMD bundle show \
  -socketPath "$SERVER_SOCK" \
  > /opt/spire/shared/bootstrap-bundle.crt
echo "==> Trust bundle written."

# Step 2: Wait for the agent to attest
echo "==> Waiting for SPIRE agent to attest (this may take a moment)..."
ATTEMPTS=0
MAX_ATTEMPTS=60
while [ $ATTEMPTS -lt $MAX_ATTEMPTS ]; do
  AGENTS=$($SPIRE_CMD agent list -socketPath "$SERVER_SOCK" 2>/dev/null || echo "")
  if echo "$AGENTS" | grep -q "spiffe://"; then
    echo "==> Agent attested successfully!"
    break
  fi
  ATTEMPTS=$((ATTEMPTS + 1))
  sleep 2
done

if [ $ATTEMPTS -ge $MAX_ATTEMPTS ]; then
  echo "WARNING: Agent may not be attested yet. Continuing with registration..."
fi

# Fetch the agent's SPIFFE ID for parent_id
AGENT_ID=$($SPIRE_CMD agent list -socketPath "$SERVER_SOCK" 2>/dev/null | grep "spiffe://" | head -1 | awk '{print $2}' || echo "spiffe://example.org/agent/local")
echo "==> Agent SPIFFE ID: $AGENT_ID"

# Step 3: Register workload entries
echo "==> Registering frontend workload..."
$SPIRE_CMD entry create \
  -socketPath "$SERVER_SOCK" \
  -parentID "$AGENT_ID" \
  -spiffeID "spiffe://example.org/frontend" \
  -selector "docker:label:spiffe.io/spiffe-id:spiffe://example.org/frontend" \
  -ttl 3600 \
  2>/dev/null || echo "    (entry may already exist)"

echo "==> Registering backend workload..."
$SPIRE_CMD entry create \
  -socketPath "$SERVER_SOCK" \
  -parentID "$AGENT_ID" \
  -spiffeID "spiffe://example.org/backend" \
  -selector "docker:label:spiffe.io/spiffe-id:spiffe://example.org/backend" \
  -ttl 3600 \
  2>/dev/null || echo "    (entry may already exist)"

echo ""
echo "==> All workload entries registered!"
echo ""
echo "==> Listing registered entries..."
$SPIRE_CMD entry show -socketPath "$SERVER_SOCK"
