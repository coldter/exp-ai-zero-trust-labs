# Lab 07: Identity-Aware Proxy with Pomerium

## What You Will Learn

- The identity-aware proxy pattern: add zero-trust to any app without code changes
- Google's BeyondCorp model: per-app access instead of network-level VPN
- Route-level authorization policies (group-based, role-based)
- JWT assertion headers: how backends learn the caller's identity
- Why VPNs are being replaced by identity-aware proxies
- Continuous verification at the proxy layer
- Comparison: VPN vs SSH tunnel vs IAP vs service mesh

## Prerequisites

- Docker and Docker Compose v2
- Completed Lab 01 (certificate concepts) and ideally Lab 02 (Keycloak/OIDC)
- A web browser for interactive testing
- curl and jq

## Architecture

```
  +----------+
  |  Browser |
  |  (User)  |
  +----+-----+
       |
       | HTTPS (TLS)
       |
  +----+-----+          +-----------+
  | Pomerium |---OIDC-->| Keycloak  |
  | (IAP)    |<---------|  (IdP)    |
  | :443     |          | :8080     |
  +----+-----+          +-----+-----+
       |                      |
       | routes based on      | Postgres
       | identity + policy    | backend
       |                      |
  +----+----+----+-------+    |
  |         |             |   |
  v         v             v   v
+------+ +--------+ +-------++------+
|public| |internal| | admin || KC   |
| app  | | app    | | app   || DB   |
|:3000 | | :3000  | | :3000 |+------+
+------+ +--------+ +-------+
 any       admin      admin
 user      developer  only
```

**How it works:**
1. User requests `https://admin.localhost.pomerium.io`
2. Pomerium checks: is the user authenticated? If not, redirect to Keycloak
3. User logs in at Keycloak, gets redirected back with OIDC tokens
4. Pomerium checks the route policy: does this user's group match?
5. If allowed, Pomerium proxies the request and injects identity headers
6. The backend app sees `X-Pomerium-Jwt-Assertion` with the full user identity

**Users pre-configured in Keycloak:**

| User | Password | Group | Public App | Internal App | Admin App |
|------|----------|-------|-----------|-------------|----------|
| alice | alice123 | admin | yes | yes | yes |
| bob | bob123 | developer | yes | yes | no |
| charlie | charlie123 | viewer | yes | no | no |

## Quick Start

```bash
make up      # Start Keycloak + Pomerium + backend apps
make test    # Verify everything works
make down    # Tear it all down
```

## Step-by-Step Guide

### Step 1: Start the Environment

```bash
make up
```

This starts Keycloak (with a pre-configured realm), Pomerium, and three
backend applications. Keycloak takes about 30 seconds to initialize.

### Step 2: Configure DNS (Required for Browser Testing)

Add these entries to your `/etc/hosts` file:

```
127.0.0.1 authenticate.localhost.pomerium.io
127.0.0.1 public.localhost.pomerium.io
127.0.0.1 internal.localhost.pomerium.io
127.0.0.1 admin.localhost.pomerium.io
```

### Step 3: Verify Keycloak is Running

Open http://localhost:8080 in your browser. Log in with `admin / admin`.

Navigate to the `zero-trust` realm and verify the users exist:
- alice (admin group)
- bob (developer group)
- charlie (viewer group)

### Step 4: Access the Public App as Alice

Open https://public.localhost.pomerium.io in your browser.

1. Pomerium redirects you to Keycloak for login
2. Log in as `alice / alice123`
3. You are redirected back to the public app
4. The app displays your identity headers injected by Pomerium

Notice the `X-Pomerium-Jwt-Assertion` header -- this is a JWT containing
your full identity. The backend did not implement any authentication; Pomerium
handled everything.

### Step 5: Test Authorization Policies

Try accessing different apps as different users (use incognito windows or
different browsers to maintain separate sessions):

**As alice (admin):**
- https://public.localhost.pomerium.io -- allowed
- https://internal.localhost.pomerium.io -- allowed
- https://admin.localhost.pomerium.io -- allowed

**As bob (developer):**
- https://public.localhost.pomerium.io -- allowed
- https://internal.localhost.pomerium.io -- allowed
- https://admin.localhost.pomerium.io -- **denied**

**As charlie (viewer):**
- https://public.localhost.pomerium.io -- allowed
- https://internal.localhost.pomerium.io -- **denied**
- https://admin.localhost.pomerium.io -- **denied**

### Step 6: Inspect the JWT Header

When you access a backend app, look at the "Decoded JWT Payload" section.
It contains:

- `sub`: User identifier
- `email`: User's email
- `groups`: User's group membership (used for authorization decisions)
- `iat` / `exp`: Token timestamps

### Step 7: Verify Network Isolation

Backend apps are NOT accessible directly from your host machine. Try:

```bash
# This should fail -- backends are only reachable through Pomerium
curl -s http://localhost:3000/healthz
```

This is intentional. The Docker network ensures that all traffic goes
through the identity-aware proxy. Even if an attacker is on your network,
they cannot reach the backends without authenticating through Pomerium.

### Step 8: Examine the Pomerium Configuration

Look at `configs/pomerium-config.yaml`. Each route defines:
- `from`: The public URL
- `to`: The internal backend URL
- `policy`: Who is allowed to access this route
- `pass_identity_headers`: Whether to inject identity headers

## Experiments

1. **Access admin app as bob (developer)**: Bob should be denied because
   the admin app requires the `admin` group.

2. **Decode the JWT**: Copy the `X-Pomerium-Jwt-Assertion` header value
   and decode it:
   ```bash
   echo "<jwt-token>" | bash scripts/show-jwt-headers.sh
   ```

3. **Remove a user from a group in Keycloak**: Go to Keycloak admin
   (http://localhost:8080), find alice, remove her from the admin group.
   Try to access the admin app again -- should be denied.

4. **Try to bypass Pomerium**: Attempt to reach `admin-app:3000` directly.
   The Docker network prevents this, demonstrating defense in depth.

5. **Add a custom route**: Edit `configs/pomerium-config.yaml` to add a
   new route with a custom policy, then restart Pomerium:
   ```bash
   docker compose restart pomerium
   ```

6. **Inspect Pomerium logs**: Watch authorization decisions in real time:
   ```bash
   docker compose logs -f pomerium
   ```

## Key Takeaways

- **Zero-trust without code changes**: Pomerium adds authentication and
  authorization to any HTTP application without modifying the app. The
  backends have zero auth logic.

- **BeyondCorp model**: Access is granted per-application based on identity
  and context, not network location. This replaces VPN-based access.

- **Policy at the edge**: Authorization policies are defined in Pomerium's
  config, not in each application. This centralizes policy management
  and makes it auditable.

- **JWT headers = identity propagation**: Backends receive the user's
  identity in a JWT header, so they can make fine-grained decisions
  without implementing authentication themselves.

- **Network isolation is defense in depth**: Even with an IAP, backends
  should be unreachable except through the proxy. Docker network isolation
  demonstrates this principle.

- **VPN replacement**: Instead of giving users network-level access to
  everything (VPN), an IAP gives per-app access to specific applications
  based on who the user is and what group they belong to.

## Cleanup

```bash
make down    # Stop and remove all containers, networks, and volumes
make clean   # Same as down
```
