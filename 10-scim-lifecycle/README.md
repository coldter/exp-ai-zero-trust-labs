# Lab 10: SCIM Provisioning Pipeline

## What You Will Learn

- What SCIM 2.0 is and why automated provisioning matters for zero trust
- Build a SCIM bridge that syncs users from Keycloak to a target application
- Automate user provisioning: create a user in the IdP and watch it appear in the app
- Automate deprovisioning: disable a user in the IdP and watch access get revoked
- Synchronize group membership and map IdP groups to application roles
- Handle provisioning errors and eventual consistency
- Compare real-time (webhook) vs batch sync patterns

## Prerequisites

- Lab 02 (Identity Provider) completed or familiarity with Keycloak
- Docker and Docker Compose v2 installed
- `curl` and `jq` available on your system

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Docker Network: zt-scim                       │
│                                                                  │
│  ┌──────────────┐       ┌────────────────┐                      │
│  │  PostgreSQL   │◄──────│   Keycloak      │                     │
│  │  (keycloak-db)│       │   (IdP source)  │                     │
│  │               │       │   Port: 8080    │                     │
│  └──────────────┘       └───────┬────────┘                      │
│                                 │                                │
│                                 │ Keycloak Admin API             │
│                                 │ (poll for changes)             │
│                                 ▼                                │
│                        ┌────────────────┐                       │
│                        │  SCIM Bridge    │                       │
│                        │  (Python sync   │                       │
│                        │   service)      │                       │
│                        │  Port: 8000    │                       │
│                        └───────┬────────┘                       │
│                                │                                │
│                                │ SCIM 2.0 API                   │
│                                │ (POST/PUT/PATCH/DELETE)        │
│                                ▼                                │
│  ┌──────────────┐       ┌────────────────┐                      │
│  │  SQLite       │◄──────│  Target App     │                     │
│  │  (app DB)     │       │  (SCIM server)  │                     │
│  │               │       │  Port: 8001    │                     │
│  └──────────────┘       └────────────────┘                      │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
make up      # Start Keycloak, SCIM bridge, and target app
make test    # Run automated verification
make down    # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Lab Environment

```bash
make up
```

This starts:
- **Keycloak** with the `zero-trust` realm and sample users (alice, bob, charlie)
- **SCIM Bridge**: Python service that polls Keycloak for changes and pushes them
  to the target app via SCIM 2.0
- **Target App**: Flask application with SCIM 2.0 endpoints (/Users, /Groups)

### Step 2: Understand SCIM 2.0

SCIM (System for Cross-domain Identity Management) is a REST API standard for
managing user identities across systems.

Key SCIM 2.0 endpoints:

| Method | Endpoint | Purpose |
|--------|----------|---------|
| GET | /Users | List all users |
| POST | /Users | Create a user |
| GET | /Users/{id} | Get a specific user |
| PUT | /Users/{id} | Replace a user |
| PATCH | /Users/{id} | Update specific fields |
| DELETE | /Users/{id} | Delete a user |
| GET | /Groups | List all groups |
| POST | /Groups | Create a group |
| PATCH | /Groups/{id} | Update group membership |

### Step 3: Verify Initial Sync

After startup, the SCIM bridge performs an initial sync:

```bash
# Check users in the target app
curl -s http://localhost:8001/scim/v2/Users | jq '.Resources[].userName'

# Check groups in the target app
curl -s http://localhost:8001/scim/v2/Groups | jq '.Resources[].displayName'

# Compare with Keycloak users
./scripts/show-users.sh
```

### Step 4: Create a New User in Keycloak

```bash
# Create a new user "dave" in Keycloak
./scripts/create-user-in-idp.sh dave dave@zero-trust.lab developer

# Trigger a sync
./scripts/trigger-sync.sh

# Verify dave appears in the target app
curl -s http://localhost:8001/scim/v2/Users | jq '.Resources[] | select(.userName=="dave")'
```

### Step 5: Modify User Attributes

```bash
# Change dave's email in Keycloak
./scripts/update-user-in-idp.sh dave email dave-new@zero-trust.lab

# Trigger sync
./scripts/trigger-sync.sh

# Verify the change propagated
curl -s http://localhost:8001/scim/v2/Users | jq '.Resources[] | select(.userName=="dave") | .emails'
```

### Step 6: Test Deprovisioning

This is the most critical lifecycle event. Forgotten accounts are security holes.

```bash
# Disable dave in Keycloak
./scripts/disable-user-in-idp.sh dave

# Trigger sync
./scripts/trigger-sync.sh

# Verify dave is deprovisioned (active=false)
curl -s http://localhost:8001/scim/v2/Users | jq '.Resources[] | select(.userName=="dave") | {userName, active}'
```

### Step 7: Group Synchronization

```bash
# Add bob to the admin group in Keycloak
./scripts/change-group-in-idp.sh bob admin add

# Sync
./scripts/trigger-sync.sh

# Verify bob's group membership in target app
curl -s http://localhost:8001/scim/v2/Users | jq '.Resources[] | select(.userName=="bob") | .groups'
```

### Step 8: Error Handling

```bash
# Stop the target app
docker stop scim-target-app

# Create a user in Keycloak
./scripts/create-user-in-idp.sh eve eve@zero-trust.lab contractor

# Trigger sync (will fail, bridge logs the error)
./scripts/trigger-sync.sh

# Restart target app
docker start scim-target-app

# Trigger sync again (should succeed now - eventual consistency)
./scripts/trigger-sync.sh

# Verify eve exists
curl -s http://localhost:8001/scim/v2/Users | jq '.Resources[] | select(.userName=="eve")'
```

### Step 9: Batch vs Real-Time Sync

The SCIM bridge supports both modes:

```bash
# View the sync log
curl -s http://localhost:8000/api/sync/log | jq .

# Check the bridge status
curl -s http://localhost:8000/api/status | jq .
```

## Experiments

1. **Create 10 users rapidly**: Use a loop to create users and observe sync timing.
   ```bash
   for i in $(seq 1 10); do
     ./scripts/create-user-in-idp.sh "user${i}" "user${i}@zero-trust.lab" developer
   done
   ./scripts/trigger-sync.sh
   ```

2. **Kill target app during sync**: Stop the target app mid-sync and observe
   error handling and retry behavior.

3. **Attribute propagation**: Change a user's email or name in Keycloak and
   verify it propagates through SCIM.

4. **Deprovisioning timing**: Disable a user and measure how long until access
   is actually revoked.

5. **Out-of-band conflict**: Create a user directly in the target app (via SCIM
   API), then create the same user in Keycloak. Trigger sync and observe
   conflict resolution.

6. **Audit SCIM payloads**: Check the bridge logs to see the actual SCIM HTTP
   requests and responses.

## Key Takeaways

- **Automated provisioning is essential**: Manual user management does not scale.
  When someone joins or leaves, changes must propagate automatically.

- **Deprovisioning is the critical event**: A delayed onboarding is annoying. A
  delayed deprovisioning is a security incident. Orphaned accounts are attack
  vectors.

- **SCIM standardizes provisioning**: Instead of building custom integrations for
  every app, SCIM provides a REST API standard that any app can implement.

- **Push vs pull tradeoffs**: Real-time webhooks are faster but less reliable.
  Batch polling is slower but handles failures gracefully. Most production systems
  use both.

- **Eventual consistency**: Distributed identity systems are eventually consistent.
  Design for this by using sync loops with retry logic.

- **JML lifecycle** (Joiner/Mover/Leaver): Zero trust requires that identity
  changes propagate to all systems. SCIM automates the Joiner (provision),
  Mover (update groups/roles), and Leaver (deprovision) events.

## Cleanup

```bash
make down
```

This removes all containers, networks, volumes, and databases.
