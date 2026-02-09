# Lab 08: Dynamic Secrets with HashiCorp Vault

## What You Will Learn

- Why hardcoded secrets are dangerous (git leaks, stolen backups, no rotation)
- How to run Vault in dev mode and with a file storage backend
- Static secrets with KV v2: store, version, and rollback
- Dynamic database credentials: Vault generates unique Postgres creds per request
- Lease management: TTL, renewal, and revocation
- AppRole authentication for machine-to-machine access
- Transit secrets engine: encryption as a service
- PKI secrets engine: Vault as an internal Certificate Authority
- Path-based policies for least-privilege secret access

## Prerequisites

- Labs 01-02 completed (understanding of certificates and identity)
- Docker and Docker Compose v2
- `curl` and `jq` installed
- `make` installed

## Architecture

```
 +--------------------------------------------------+
 |                  Docker Network                   |
 |                                                   |
 |  +-----------+     +------------+     +--------+  |
 |  |           |     |            |     |        |  |
 |  |   Vault   |<--->|  Sample    |     | Postgres|  |
 |  |  Server   |     |   App      |---->|  DB    |  |
 |  |           |     | (Python)   |     |        |  |
 |  +-----------+     +------------+     +--------+  |
 |    :8200              :5000             :5432      |
 |                                                   |
 |  Flow:                                            |
 |  1. App authenticates to Vault via AppRole        |
 |  2. App requests dynamic DB credentials           |
 |  3. Vault creates temp Postgres user              |
 |  4. App connects to Postgres with temp creds      |
 |  5. Lease expires -> Vault revokes Postgres user   |
 +--------------------------------------------------+
```

## Quick Start

```bash
make up        # Start Vault, Postgres, and the sample app
make test      # Run automated verification
make down      # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start Vault in Dev Mode

```bash
make up
```

This starts Vault in dev mode (auto-unsealed, root token = `root-token`),
PostgreSQL, and a sample Python application.

Open the Vault UI at http://localhost:8200 and log in with token `root-token`.

### Step 2: Store a Static Secret in KV v2

```bash
# Enable KV v2 (already enabled at secret/ in dev mode)
export VAULT_ADDR=http://127.0.0.1:8200
export VAULT_TOKEN=root-token

# Store a secret
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  --request POST \
  --data '{"data": {"username": "admin", "password": "s3cret"}}' \
  $VAULT_ADDR/v1/secret/data/myapp/config | jq .

# Read it back
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  $VAULT_ADDR/v1/secret/data/myapp/config | jq .data.data

# Update it (creates version 2)
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  --request POST \
  --data '{"data": {"username": "admin", "password": "n3w-s3cret"}}' \
  $VAULT_ADDR/v1/secret/data/myapp/config | jq .

# Read version 1 (rollback)
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  "$VAULT_ADDR/v1/secret/data/myapp/config?version=1" | jq .data.data
```

### Step 3: Configure the Database Secrets Engine

```bash
make vault-init
```

This runs `scripts/init-vault.sh` which:
- Enables the database secrets engine
- Configures the PostgreSQL connection
- Creates a role that generates credentials with a 1-minute TTL

### Step 4: Generate Dynamic Database Credentials

```bash
make get-dynamic-cred
```

Each call generates a **unique** username/password pair that only lives for
the configured TTL (1 minute by default in this lab).

```bash
# Generate credentials manually
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  $VAULT_ADDR/v1/database/creds/app-role | jq .

# Note the lease_id and lease_duration
# Try connecting to Postgres with these creds
```

### Step 5: Watch Lease Expiration

```bash
# Generate a credential and save the lease_id
CRED=$(curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  $VAULT_ADDR/v1/database/creds/app-role)
echo $CRED | jq .
LEASE_ID=$(echo $CRED | jq -r .lease_id)

# Wait 60+ seconds, then try to use the credentials
# They will have been revoked automatically!
```

### Step 6: Set Up AppRole Authentication

```bash
# This is done by init-vault.sh, but here's what happens:
# 1. Enable AppRole auth method
# 2. Create a policy for the app
# 3. Create an AppRole with that policy
# 4. Retrieve role_id and secret_id
```

### Step 7: Run the Sample Application

The sample app (`app/main.py`) demonstrates the full flow:
1. Authenticates to Vault using AppRole (role_id + secret_id)
2. Requests dynamic PostgreSQL credentials
3. Connects to PostgreSQL and runs a query
4. Returns results via HTTP API

```bash
# The app is already running on port 5000
curl -s http://localhost:5000/health | jq .
curl -s http://localhost:5000/db-test | jq .
```

### Step 8: Transit Secrets Engine (Encryption as a Service)

```bash
make encrypt-data
```

Transit lets you encrypt/decrypt data without your app ever seeing the
encryption keys.

```bash
# Encrypt data
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  --request POST \
  --data '{"plaintext": "'$(echo -n "my secret data" | base64)'"}' \
  $VAULT_ADDR/v1/transit/encrypt/my-app-key | jq .

# Decrypt data (use the ciphertext from above)
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  --request POST \
  --data '{"ciphertext": "vault:v1:..."}' \
  $VAULT_ADDR/v1/transit/decrypt/my-app-key | jq .
```

### Step 9: PKI Secrets Engine (Vault as a CA)

```bash
# Setup is done by scripts/setup-pki.sh
# Request a certificate
curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
  --request POST \
  --data '{"common_name": "myapp.internal", "ttl": "24h"}' \
  $VAULT_ADDR/v1/pki/issue/internal-app | jq .data.certificate
```

### Step 10: Policies - Least Privilege

Examine the policy files in `configs/vault-policies/`:

```bash
# The app-policy only allows:
# - Reading dynamic DB credentials
# - Encrypting/decrypting with Transit
# - Reading KV secrets under myapp/

# Try accessing something outside the policy:
APP_TOKEN=$(cat /tmp/vault-app-token 2>/dev/null || echo "check init-vault.sh output")
curl -s --header "X-Vault-Token: $APP_TOKEN" \
  $VAULT_ADDR/v1/secret/data/other-app/config | jq .
# -> Permission denied!
```

## Experiments

1. **Generate 5 dynamic DB creds simultaneously** - verify each is unique
   ```bash
   for i in $(seq 1 5); do
     curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
       $VAULT_ADDR/v1/database/creds/app-role | jq -r .data.username
   done
   ```

2. **Let a lease expire** - wait 60s, then try the revoked credentials against Postgres

3. **Manually revoke a lease** before its TTL:
   ```bash
   curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
     --request POST \
     --data "{\"lease_id\": \"$LEASE_ID\"}" \
     $VAULT_ADDR/v1/sys/leases/revoke | jq .
   ```

4. **Access without policy** - try to read a path your token doesn't allow

5. **Rotate Transit encryption key**:
   ```bash
   curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
     --request POST \
     $VAULT_ADDR/v1/transit/keys/my-app-key/rotate | jq .
   # Old ciphertext still decrypts!
   ```

6. **Seal Vault** and observe all operations fail:
   ```bash
   curl -s --header "X-Vault-Token: $VAULT_TOKEN" \
     --request POST $VAULT_ADDR/v1/sys/seal
   # Now try any operation - it will fail
   # Unseal: make vault-unseal
   ```

7. **Audit logging** - check Vault's audit log for every operation:
   ```bash
   docker compose logs vault | grep "audit"
   ```

## Key Takeaways

- **Never hardcode secrets**: Use a secrets manager like Vault
- **Dynamic secrets** are generated on demand, unique per consumer, and auto-expire
- **Leases** ensure credentials have a limited lifetime (minutes or hours, not years)
- **Zero standing credentials**: credentials only exist when actively needed
- **AppRole** lets services authenticate to Vault without human interaction
- **Transit engine** encrypts data without exposing encryption keys to applications
- **PKI engine** turns Vault into an internal CA for short-lived TLS certificates
- **Policies** enforce least-privilege: each service only accesses what it needs

## Cleanup

```bash
make down
```

This removes all containers, volumes, and generated credentials.
