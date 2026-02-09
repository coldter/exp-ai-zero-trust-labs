# Lab 13: Credential Compromise Simulation

## What You Will Learn

- How credential theft happens in practice (token leakage, environment variables, logs)
- Token replay attacks: using a stolen token from a different location
- Lateral movement: how a compromised service credential spreads through flat networks
- Credential stuffing: automated brute force against authentication endpoints
- Blast radius measurement: quantifying what an attacker can access with stolen credentials
- Detection signals: how zero-trust monitoring catches these attacks
- Containment: revoking compromised credentials and measuring response time
- Timeline reconstruction from logs after an incident

## Prerequisites

- Docker and Docker Compose v2
- curl and jq installed
- Understanding of token-based authentication (Labs 01-02)

## Architecture

```
                          ATTACKER CONTAINER
                          (curl, jq, netcat)
                               |
            +------------------+------------------+
            |                  |                  |
            v                  v                  v
    +---------------+  +---------------+  +---------------+
    |  Auth Server  |  |  API Server   |  |   Database    |
    |  (token       |  |  (resource    |  |  (PostgreSQL) |
    |   issuer)     |  |   gateway)    |  |               |
    |  :8081        |  |  :8082        |  |  :5432        |
    +-------+-------+  +-------+-------+  +-------+-------+
            |                  |                  |
            +------------------+------------------+
                               |
                        zt-attack-net
                      (Docker network)

    Attack Flow:
    1. Token Theft    -->  Steal token from auth server logs
    2. Token Replay   -->  Use stolen token from attacker container
    3. Lateral Move   -->  Pivot from API server to database
    4. Cred Stuffing  -->  Brute force the auth endpoint
```

## Quick Start

```bash
make up        # Start the target environment and attacker container
make test      # Verify environment is healthy and ready for exercises
make down      # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Lab Environment

```bash
make up
```

This launches an auth server, API server, database, and an attacker container.

### Step 2: Verify the Environment

```bash
make test
```

### Step 3: Run Scenario 1 -- Token Theft and Replay

```bash
make scenario-1-token-theft
```

Walk through the guided exercise:
1. A legitimate user authenticates and receives a token
2. The attacker extracts the token from the auth server logs
3. The attacker replays the token from a different IP address
4. Observe what the attacker can access with the stolen token
5. Revoke the token and verify the attacker is locked out

### Step 4: Run Scenario 2 -- Lateral Movement

```bash
make scenario-2-lateral-movement
```

1. The attacker has a single compromised service credential
2. Attempt to access other services (database, admin endpoints)
3. Compare blast radius with and without network segmentation

### Step 5: Run Scenario 3 -- Credential Stuffing

```bash
make scenario-3-session-hijack
```

1. The attacker runs a dictionary attack against the auth endpoint
2. Observe the brute force pattern in the logs
3. Check if rate limiting activates
4. Measure how many attempts before detection

### Step 6: Measure Blast Radius

```bash
make measure-blast-radius
```

Quantifies the damage an attacker could cause with each type of
compromised credential.

### Step 7: Reconstruct the Timeline

```bash
make reconstruct-timeline
```

Builds a timeline of all attack events from the logs, showing
the progression from initial access to data access.

## Experiments

1. **Reduce token TTL**: Edit `configs/auth-config.json` to set token TTL to
   60 seconds instead of 3600. Run scenario 1 again -- how does this change
   the blast radius?

2. **Enable rate limiting**: Set `rate_limit_enabled: true` in the auth config.
   Run scenario 3 and observe how quickly the attacker is blocked.

3. **Compare detection time**: Run scenario 1 with and without log monitoring.
   How much longer does it take to notice the breach without observability?

4. **Timeline reconstruction**: After running all scenarios, use
   `make reconstruct-timeline` to build the full attack narrative from logs.

5. **Blast radius reduction**: Calculate the ratio of actual vs potential
   damage for each scenario. What controls reduced the blast radius most?

## Key Takeaways

- **Assume breach** is a core zero-trust principle. It is not a matter of
  whether credentials will be compromised, but when.
- **Token theft** is one of the most common attack vectors. Tokens leak through
  logs, environment variables, browser storage, and network interception.
- **Short-lived tokens** dramatically reduce blast radius. A 5-minute token is
  far less dangerous than a 1-hour token.
- **Lateral movement** is trivial on flat networks. Microsegmentation limits
  what a compromised service can reach.
- **Detection speed matters**. The difference between detecting an attack in
  1 minute vs 1 hour is the difference between losing one record and losing
  the entire database.
- **Blast radius measurement** turns security from qualitative ("we think we're
  safe") to quantitative ("an attacker with this credential can access 3 of 47
  endpoints").

## Cleanup

```bash
make down
```

This removes all containers, volumes, networks, and generated artifacts.

**IMPORTANT**: This is an EDUCATIONAL lab for authorized personal learning only.
All attacks run against your own local Docker environment. No actual malicious
tools are used -- only curl, jq, and bash scripting.
