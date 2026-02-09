# Lab 05: Zero-Trust SSH with Certificates

## What You Will Learn

- Why SSH key sprawl is a security problem and how certificates solve it
- Set up an SSH Certificate Authority using step-ca
- Issue host certificates so clients trust servers without TOFU
- Issue user certificates with principals and short lifetimes
- Eliminate authorized_keys files entirely
- Configure force-command restrictions to limit certificate scope
- Observe certificate expiration and revocation in action

## Prerequisites

- Lab 01 (Certificate Authority) completed or familiarity with PKI basics
- Docker and Docker Compose v2 installed
- `ssh-keygen` available on your system (usually pre-installed)

## Architecture

```
┌───────────────────────────────────────────────────────────────┐
│                   Docker Network: zt-ssh                      │
│                                                               │
│  ┌─────────────────┐                                          │
│  │    step-ca       │   SSH Certificate Authority              │
│  │  (SSH CA)        │   - Issues user certificates             │
│  │  Port: 9000      │   - Issues host certificates             │
│  │                  │   - Manages certificate lifecycle         │
│  └──────┬──────────┘                                          │
│         │ Signs certs                                          │
│         │                                                      │
│    ┌────┴───────────┬──────────────────┐                      │
│    │                │                  │                       │
│  ┌─▼──────────┐  ┌─▼──────────┐  ┌───▼─────────┐            │
│  │ ssh-server-1│  │ ssh-server-2│  │  ssh-client  │           │
│  │ (web-prod)  │  │ (db-staging)│  │  (user       │           │
│  │ Port: 2201  │  │ Port: 2202  │  │   workstation)│          │
│  │             │  │             │  │              │            │
│  │ Host cert:  │  │ Host cert:  │  │ User cert:   │           │
│  │  web-prod   │  │  db-staging │  │  alice/bob   │           │
│  │             │  │             │  │  principals   │           │
│  │ Principals: │  │ Principals: │  │              │            │
│  │  admin,     │  │  admin,     │  │  TTL: 5 min  │           │
│  │  developer  │  │  admin      │  │              │            │
│  └────────────┘  └────────────┘  └──────────────┘            │
└───────────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
make up      # Start SSH CA and servers, issue certificates
make test    # Run automated verification
make down    # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Lab Environment

```bash
make up
```

This starts:
- **step-ca**: SSH Certificate Authority
- **ssh-server-1** ("web-prod"): Accepts cert-authenticated SSH connections
- **ssh-server-2** ("db-staging"): Another SSH server with different principal requirements
- **ssh-client**: Container where you issue certs and SSH from

### Step 2: Understand the Problem with SSH Keys

Traditional SSH authentication has serious problems at scale:

- **Key sprawl**: Every user has a key pair on every machine. N users x M servers = N*M entries in authorized_keys
- **No expiration**: SSH keys never expire. A leaked key is valid forever
- **No revocation**: Removing access means finding and deleting keys from every server
- **TOFU vulnerability**: First SSH connection asks "trust this fingerprint?" - everyone types "yes"

### Step 3: Issue a Host Certificate

Host certificates let clients verify the server's identity without TOFU:

```bash
# From the ssh-client container, issue a host cert for ssh-server-1
docker exec ssh-client bash /scripts/issue-host-cert.sh ssh-server-1 web-prod
```

The host certificate tells clients: "step-ca vouches that this server is really web-prod."

### Step 4: Issue a User Certificate

User certificates replace authorized_keys entirely:

```bash
# Issue a user cert for alice with 5-minute lifetime
docker exec ssh-client bash /scripts/issue-user-cert.sh alice admin,developer 5m

# Issue a cert for bob with only the developer principal
docker exec ssh-client bash /scripts/issue-user-cert.sh bob developer 5m
```

### Step 5: SSH Using Certificates

```bash
# Alice can SSH to both servers (she has admin and developer principals)
docker exec ssh-client ssh -o StrictHostKeyChecking=no \
  -i /certs/alice alice@ssh-server-1

# Bob can SSH to server-1 (developer principal allowed)
docker exec ssh-client ssh -o StrictHostKeyChecking=no \
  -i /certs/bob bob@ssh-server-1
```

### Step 6: Observe Certificate Expiration

```bash
# Issue a cert with 30-second lifetime
docker exec ssh-client bash /scripts/issue-user-cert.sh alice admin 30s

# SSH immediately (works)
docker exec ssh-client ssh -i /certs/alice alice@ssh-server-1 whoami

# Wait 30 seconds, try again (fails)
sleep 35
docker exec ssh-client ssh -i /certs/alice alice@ssh-server-1 whoami
```

### Step 7: Test Principal Restrictions

```bash
# Bob has only 'developer' principal. Server-2 requires 'admin'.
# This should fail:
docker exec ssh-client ssh -i /certs/bob bob@ssh-server-2 whoami
```

### Step 8: Inspect a Certificate

```bash
# View the details of a user certificate
docker exec ssh-client ssh-keygen -L -f /certs/alice-cert.pub

# View a host certificate
docker exec ssh-server-1 ssh-keygen -L -f /etc/ssh/ssh_host_ecdsa_key-cert.pub
```

### Step 9: Force-Command Restrictions

```bash
# Issue a cert that only allows 'ls /tmp'
docker exec ssh-client bash /scripts/issue-user-cert.sh alice admin 5m "ls /tmp"

# This works (runs the allowed command)
docker exec ssh-client ssh -i /certs/alice alice@ssh-server-1

# Trying any other command fails
docker exec ssh-client ssh -i /certs/alice alice@ssh-server-1 "cat /etc/passwd"
```

## Experiments

1. **Compare key vs cert auth**: Remove authorized_keys, use only certificates.
   Notice that no per-server configuration is needed.

2. **Race against expiration**: Issue a cert with 10-second lifetime. Try to use
   it before and after expiration.

3. **Inspect a certificate**: Run `ssh-keygen -L -f /certs/alice-cert.pub` and
   examine every field: type, public key, serial, valid principals, validity,
   extensions, and signature.

4. **Wrong principal**: Issue a cert with principal "contractor" and try to SSH
   to a server that only accepts "admin" or "developer".

5. **Force-command**: Issue a restricted cert and try to run commands outside the
   allowed set.

6. **Revoke a certificate**: Use `step ssh revoke` and try to connect.

## Key Takeaways

- **SSH certificates eliminate key sprawl**: Instead of distributing public keys
  to every server, you distribute only the CA's public key. Users prove identity
  with short-lived certificates.

- **Host certificates eliminate TOFU**: Clients trust the CA, so they can verify
  any server signed by that CA on first connection. No more "trust this fingerprint?"
  prompts.

- **Short-lived certificates reduce blast radius**: A stolen certificate expires
  in minutes, not never. This is dramatically better than permanent SSH keys.

- **Principals provide authorization**: A certificate does not just prove identity;
  it also declares what the user is allowed to do (which principals they can use).

- **Force-commands limit damage**: Even with a valid certificate, you can restrict
  what commands the user can execute.

- **This is zero-trust SSH**: Every connection requires a fresh, CA-signed,
  time-limited, principal-scoped credential. No permanent trust.

## Cleanup

```bash
make down
```

This removes all containers, networks, volumes, and generated certificates.
