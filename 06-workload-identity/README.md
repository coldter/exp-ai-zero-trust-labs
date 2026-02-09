# Lab 06: Workload Identity with SPIFFE/SPIRE

## What You Will Learn

- Why machine-to-machine authentication is hard (shared secrets rot, IPs change)
- The SPIFFE standard: universal identity for workloads (`spiffe://trust-domain/path`)
- SPIRE: the runtime that issues and manages SPIFFE identities
- Workload attestation: how SPIRE identifies which workload is which
- SVIDs (SPIFFE Verifiable Identity Documents): short-lived X.509 certs
- Automatic certificate rotation with zero downtime
- How SPIFFE differs from traditional PKI (identity is the workload, not the host)
- Trust domain federation between organizations

## Prerequisites

- Docker and Docker Compose v2
- Completed Lab 01 (Certificate Authority concepts)
- curl and jq (for testing)

## Architecture

```
                    +-------------------+
                    |   SPIRE Server    |
                    |  (Trust Authority)|
                    | trust_domain:     |
                    | example.org       |
                    +--------+----------+
                             |
                    attestation + SVID issuance
                             |
                    +--------+----------+
                    |   SPIRE Agent     |
                    | (Node Attestor +  |
                    |  Workload         |
                    |  Attestor)        |
                    +----+----+----+----+
                         |    |    |
               +---------+   |    +----------+
               |              |               |
        +------+------+ +----+------+  +-----+-----+
        |  Frontend   | |  Backend  |  | Registrar  |
        |  :8080      | |  :8443    |  | (init)     |
        | spiffe://   | | spiffe:// |  +------------+
        | example.org/| | example.org/
        | frontend    | | backend   |
        +------+------+ +-----+----+
               |               |
               +--- mTLS ------+
               (via SPIFFE SVIDs)
```

**How it works:**
1. SPIRE Server starts as the trust authority for `example.org`
2. SPIRE Agent attests itself to the server using a join token
3. Registrar creates workload entries mapping Docker labels to SPIFFE IDs
4. Frontend and Backend obtain SVIDs through the Workload API
5. Services communicate using mTLS with their SVIDs -- no manual cert management

## Quick Start

```bash
make up      # Start SPIRE + workloads
make test    # Verify everything works
make down    # Tear it all down
```

## Step-by-Step Guide

### Step 1: Start SPIRE Server

```bash
make up
```

This starts the SPIRE server, which initializes the trust domain `example.org`
and creates its own CA for signing SVIDs.

Verify the server is healthy:

```bash
docker compose exec spire-server /opt/spire/bin/spire-server healthcheck
```

### Step 2: Verify Agent Attestation

The SPIRE agent attests itself to the server using a join token (a simple
bootstrap mechanism for labs). In production, you would use cloud-specific
attestors (AWS IID, GCP token, etc.).

```bash
# List attested agents
docker compose exec spire-server /opt/spire/bin/spire-server agent list
```

You should see an agent with a SPIFFE ID like `spiffe://example.org/agent/local`.

### Step 3: Examine Registration Entries

Registration entries tell SPIRE which SPIFFE ID to assign to which workload.
The registrar container created these at startup:

```bash
docker compose exec spire-server /opt/spire/bin/spire-server entry show
```

You should see entries for:
- `spiffe://example.org/frontend` -- matched by Docker label
- `spiffe://example.org/backend` -- matched by Docker label

### Step 4: Verify Frontend Identity

The frontend service obtains its SVID automatically from the SPIRE agent:

```bash
curl -s http://localhost:8080/
```

The response shows:
- The frontend's own SPIFFE ID
- Its attempt to call the backend using mTLS with its SVID

### Step 5: Inspect SVIDs

```bash
# Show all registered identities
make show-svids
```

Each SVID is a short-lived X.509 certificate with the SPIFFE ID in the
URI SAN field. These rotate automatically before expiry.

### Step 6: Understand the mTLS Flow

When the frontend calls the backend:
1. Frontend presents its SVID (`spiffe://example.org/frontend`)
2. Backend verifies it against the SPIRE trust bundle
3. Backend presents its SVID (`spiffe://example.org/backend`)
4. Frontend verifies it against the same trust bundle
5. Both sides know exactly who they are talking to

No manual certificate management, no shared secrets, no IP-based trust.

### Step 7: Watch SVID Rotation

SVIDs are short-lived (1 hour in this lab). Force rotation:

```bash
make rotate
```

The workloads restart and obtain fresh SVIDs. In production, SPIRE rotates
SVIDs in the background without restarting the workload.

## Experiments

Try these to deepen your understanding:

1. **Inspect an SVID certificate**: Extract the SVID from a workload and
   decode it with `openssl x509 -text`. Look at the URI SAN field -- that
   is the SPIFFE ID.

2. **Kill and restart a workload**: Stop the frontend container and start it
   again. It should get a fresh SVID automatically.
   ```bash
   docker compose stop frontend
   docker compose start frontend
   ```

3. **Delete a registration entry**: Remove the frontend's entry and see
   what happens.
   ```bash
   # List entries to get the entry ID
   docker compose exec spire-server /opt/spire/bin/spire-server entry show
   # Delete an entry
   docker compose exec spire-server /opt/spire/bin/spire-server entry delete -entryID <ID>
   ```

4. **Add a new workload**: Register a new service and verify it gets an SVID.

5. **Examine agent attestation**: Look at the SPIRE agent logs to see the
   attestation process.
   ```bash
   docker compose logs spire-agent
   ```

6. **Check trust bundle contents**:
   ```bash
   docker compose exec spire-server /opt/spire/bin/spire-server bundle show
   ```

## Key Takeaways

- **Identity, not location**: SPIFFE identifies workloads by what they are,
  not where they are. A container can move between hosts and keep its identity.

- **No secret distribution**: Unlike shared secrets or pre-provisioned certs,
  SPIRE issues identities dynamically based on attestation. There is nothing
  to rotate manually.

- **Short-lived by design**: SVIDs expire quickly (minutes to hours). A
  compromised SVID is useless after expiry. No need for revocation infrastructure.

- **Attestation is the key**: SPIRE knows which workload is which because of
  attestation -- Docker labels, Kubernetes pod identity, AWS instance identity,
  etc. You cannot fake your identity.

- **Universal standard**: SPIFFE works across clouds, orchestrators, and
  platforms. A Kubernetes pod and a bare-metal process can both have SPIFFE
  identities and talk to each other.

- **Federation enables multi-org trust**: Two organizations with separate
  SPIRE deployments can federate their trust domains so their workloads
  can authenticate to each other.

## Cleanup

```bash
make down    # Stop and remove all containers, networks, and volumes
make clean   # Same as down
```
