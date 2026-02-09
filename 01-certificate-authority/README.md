# Lab 01: Build Your Own Certificate Authority

## What You Will Learn

- How Public Key Infrastructure (PKI) underpins zero-trust networking
- How to run a private Certificate Authority using **step-ca** (Smallstep)
- The difference between root and intermediate CAs and why offline roots matter
- How to issue short-lived TLS certificates (minutes/hours, not years)
- How mutual TLS (mTLS) works -- both sides prove their identity
- Certificate revocation strategies (CRL and OCSP)
- The ACME protocol for automated certificate management

## Prerequisites

- Docker and Docker Compose v2
- curl and jq (for testing)
- Optional: `step` CLI for local certificate inspection

## Architecture

```
 +------------------+
 |    step-ca       |    Certificate Authority
 |  (Smallstep)     |    Issues & manages certs
 |  :9000           |
 +--------+---------+
          |
          | issues certs to
          |
  +-------+--------+
  |                 |
  v                 v
+-----------+  +-----------+
| server    |  | client    |
| (nginx)   |  | (nginx)   |
| :443 TLS  |  | :80 proxy |
+-----+-----+  +-----+-----+
      |               |
      +--- mTLS ------+
           (mutual certificate verification)

  +-----------+
  | curl      |    Test container
  | (client)  |    for ad-hoc mTLS testing
  +-----------+
```

**How it works:**
1. `step-ca` starts as a full Certificate Authority
2. `cert-manager` bootstraps server and client certificates
3. `server` (nginx) requires mTLS -- clients must present a valid certificate
4. `client` (nginx proxy) connects to `server` using its client certificate
5. `curl` container lets you experiment with mTLS manually

## Quick Start

```bash
make up      # Start CA + mTLS demo
make test    # Verify everything works
make down    # Tear it all down
```

## Step-by-Step Guide

### Step 1: Start the Certificate Authority

```bash
make up
```

This starts `step-ca` and waits for it to become healthy. The CA initializes
with a root key pair and creates a default provisioner named `admin`.

Verify the CA is running:

```bash
docker compose exec step-ca step ca health \
  --ca-url https://localhost:9000 \
  --root /home/step/certs/root_ca.crt
```

### Step 2: Examine the Root Certificate

The root certificate is the trust anchor -- everything in this lab trusts it.

```bash
# Copy root cert out for inspection
docker compose cp step-ca:/home/step/certs/root_ca.crt /tmp/root_ca.crt

# Inspect it
openssl x509 -in /tmp/root_ca.crt -noout -text | head -30
```

Notice:
- `Issuer` and `Subject` are the same (it is self-signed)
- `CA:TRUE` in the Basic Constraints
- Long validity period (root CAs live for years)

### Step 3: Understand the Issued Certificates

The `cert-manager` container issued two certificates at startup:

```bash
# Inspect the server certificate
docker compose exec curl-client \
  cat /certs/server.crt | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
```

You should see:
- **Subject**: `CN=server`
- **Issuer**: The name of your CA (the intermediate)
- **Validity**: Only 24 hours (short-lived!)
- **SAN**: `server`, `localhost`, `mtls-server`

### Step 4: Test the mTLS Connection

The server requires clients to present a valid certificate. Try with the
client cert:

```bash
# This should succeed -- we present a valid client certificate
docker compose exec curl-client \
  curl -s \
    --cacert /certs/root_ca.crt \
    --cert /certs/client.crt \
    --key /certs/client.key \
    https://server:443/
```

Expected output: `mTLS connection successful!` with client identity details.

### Step 5: Try Without a Client Certificate

```bash
# This should FAIL -- no client cert presented
docker compose exec curl-client \
  curl -s -o /dev/null -w "HTTP %{http_code}\n" \
    --cacert /certs/root_ca.crt \
    https://server:443/
```

Expected: HTTP 400 (Bad Request) because the server requires a client
certificate and none was provided. This is mTLS in action -- the server
refuses to talk to unauthenticated clients.

### Step 6: Test the Client Proxy Path

The client nginx container proxies requests to the server using mTLS
behind the scenes:

```bash
# This goes through: you -> client:80 -> (mTLS) -> server:443
curl -s http://localhost:8080/
```

The client proxy handles the mTLS complexity so upstream callers do not
need to manage certificates themselves. This is a common sidecar pattern.

### Step 7: Issue a Certificate On Demand

```bash
# Issue a cert for a new service
make issue-cert SAN=my-new-service

# Or do it manually inside the CA container
docker compose exec step-ca step ca certificate \
  "my-service" /tmp/my-service.crt /tmp/my-service.key \
  --provisioner admin \
  --provisioner-password-file /home/step/secrets/password \
  --ca-url https://localhost:9000 \
  --root /home/step/certs/root_ca.crt \
  --not-after 1h \
  --force
```

### Step 8: Inspect Certificate Details

```bash
docker compose exec step-ca \
  openssl x509 -in /tmp/my-service.crt -noout -text
```

Look at the **Not Before** and **Not After** fields -- the certificate
is valid for only 1 hour. In zero-trust, short-lived credentials reduce
the blast radius of a compromised key.

## Experiments

Try these to deepen your understanding:

1. **Connect without a client cert**: Already done in Step 5. Notice how
   the server refuses the connection entirely.

2. **Issue a cert with wrong SAN**: Issue a cert for `wrong-name` and try
   to use it to connect to `server`. The TLS handshake should fail because
   the SAN does not match.

3. **Let a cert expire**: Issue a cert with `--not-after 1m` (1 minute),
   wait for it to expire, and try to use it. Observe the TLS error.

4. **Revoke a certificate**:
   ```bash
   # Get the serial number
   docker compose exec curl-client \
     openssl x509 -in /certs/client.crt -noout -serial

   # Revoke it
   make revoke-cert SERIAL=<paste-serial-here>
   ```

5. **Change the CA password**: Modify the password environment variable and
   restart. Observe that certificate issuance breaks.

6. **Bypass the proxy**: Try to reach the server directly from your host
   at `https://localhost:8443/` without a client cert. The connection is
   rejected at the TLS level.

## Key Takeaways

- **PKI is the foundation of zero-trust**: Every connection is authenticated
  using certificates, not network location or IP addresses.

- **Short-lived certificates reduce risk**: A 1-hour cert that gets
  compromised is useless in 59 minutes. Compare this to traditional 1-year
  certs.

- **mTLS authenticates both sides**: The server proves its identity to the
  client AND the client proves its identity to the server. Neither side
  trusts the other by default.

- **Automated issuance is essential**: Manual certificate management does
  not scale. step-ca supports ACME and other protocols for automation.

- **Revocation is hard**: CRLs and OCSP have latency and reliability
  challenges. Short-lived certificates are often preferred because they
  naturally expire before revocation would take effect.

- **The CA is a critical asset**: Whoever controls the CA controls trust.
  In production, the root CA key should be offline (air-gapped).

## Cleanup

```bash
make down    # Stop and remove all containers, networks, and volumes
make clean   # Same as down, plus remove generated artifacts
```
