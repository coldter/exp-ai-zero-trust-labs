# Lab 02: Identity Provider with Keycloak (OIDC & SAML)

## What You Will Learn

- Deploy Keycloak as a centralized identity provider (IdP)
- Configure OIDC Authorization Code Flow with PKCE for a web application
- Understand SAML 2.0 and when to use SAML vs OIDC
- Set up multi-factor authentication (TOTP)
- Inspect and decode JWTs (ID tokens, access tokens, refresh tokens)
- Use oauth2-proxy to add authentication to any application without code changes
- Manage token lifetimes and session policies

## Prerequisites

- Lab 01 (Certificate Authority) completed or familiarity with PKI basics
- Docker and Docker Compose v2 installed
- `curl` and `jq` available on your system

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                     Docker Network: zt-idp                  │
│                                                             │
│  ┌──────────────┐       ┌──────────────────────┐            │
│  │  PostgreSQL   │◄──────│     Keycloak          │           │
│  │  (keycloak-db)│       │  (Identity Provider)  │           │
│  │  Port: 5432   │       │  Port: 8080           │           │
│  └──────────────┘       │  Realm: zero-trust     │           │
│                         │  Users: alice,bob,      │          │
│                         │         charlie         │          │
│                         └──────┬───────────────┘            │
│                                │ OIDC / Token               │
│                    ┌───────────┼───────────┐                │
│                    │           │           │                 │
│             ┌──────▼──┐ ┌─────▼─────┐ ┌──▼───────────┐     │
│             │  Flask   │ │ oauth2-   │ │  Protected   │     │
│             │  OIDC    │ │ proxy     │ │  Backend     │     │
│             │  App     │ │           │ │  (httpbin)   │     │
│             │ Port:5000│ │ Port:4180 │ │  Port:8888   │     │
│             └─────────┘ └───────────┘ └──────────────┘     │
└─────────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
make up      # Start Keycloak, sample app, and oauth2-proxy
make test    # Run automated verification
make down    # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Lab Environment

```bash
make up
```

This starts Keycloak with PostgreSQL, a sample Flask app, oauth2-proxy, and a
protected backend. Keycloak auto-imports the `zero-trust` realm with pre-configured
users, groups, and client applications.

Wait for the readiness check to complete (Keycloak can take 30-60 seconds to start).

### Step 2: Explore Keycloak Admin Console

Open http://localhost:8080 in your browser.

- **Admin credentials**: `admin` / `admin`
- Navigate to the `zero-trust` realm (top-left dropdown)
- Explore: Users, Groups, Clients, Realm Settings

Pre-configured users (password is the same as username):

| User    | Password  | Group      | Description               |
|---------|-----------|------------|---------------------------|
| alice   | alice     | admin      | Full administrative access |
| bob     | bob       | developer  | Developer with limited access |
| charlie | charlie   | contractor | Time-limited contractor   |

### Step 3: Understand OIDC Authorization Code Flow with PKCE

The sample Flask app demonstrates the full OIDC flow:

1. User clicks "Login" in the Flask app (http://localhost:5000)
2. App redirects to Keycloak's authorization endpoint with a PKCE code challenge
3. User authenticates with Keycloak (username/password)
4. Keycloak redirects back with an authorization code
5. App exchanges the code + PKCE verifier for tokens
6. App receives: ID token (who you are), access token (what you can do), refresh token

```bash
# See this flow in action with curl:
./scripts/test-oidc-flow.sh
```

### Step 4: Inspect JWT Tokens

After logging in, the app displays the raw tokens. You can also decode them:

```bash
# Decode a token from the command line
./scripts/decode-token.sh <paste-token-here>

# Or get a token programmatically and decode it
./scripts/test-oidc-flow.sh | jq -r '.access_token' | ./scripts/decode-token.sh
```

A JWT has three parts (separated by dots):
- **Header**: algorithm and token type
- **Payload**: claims (sub, iss, exp, groups, roles, etc.)
- **Signature**: cryptographic proof that Keycloak issued this token

### Step 5: Use oauth2-proxy to Protect Any Application

oauth2-proxy sits in front of the httpbin backend and requires authentication:

```bash
# Try accessing the protected backend directly (bypasses proxy):
curl -s http://localhost:8888/get | jq .

# Access through oauth2-proxy (requires authentication):
# Open http://localhost:4180 in your browser
# You will be redirected to Keycloak to log in
```

This pattern lets you add SSO to any web application without modifying its code.

### Step 6: Token Lifetimes and Session Management

Examine how token lifetimes affect security:

```bash
# Get a token and check its expiration
TOKEN=$(./scripts/test-oidc-flow.sh 2>/dev/null | jq -r '.access_token')
./scripts/decode-token.sh "$TOKEN" | jq '{exp: .exp, iat: .iat, lifetime_seconds: (.exp - .iat)}'
```

In Keycloak Admin Console, you can change token lifetimes:
- Realm Settings -> Tokens -> Access Token Lifespan

### Step 7: OIDC vs SAML

| Feature | OIDC | SAML 2.0 |
|---------|------|----------|
| Format | JSON (JWT) | XML |
| Transport | REST/HTTP | POST/Redirect bindings |
| Best for | Modern web/mobile apps, APIs | Legacy enterprise apps |
| Token size | Small (~1 KB) | Large (~5-10 KB) |
| Discovery | Well-known endpoint | Metadata XML |
| Mobile friendly | Yes | No |

**Rule of thumb**: Use OIDC for new applications. Use SAML only when integrating
with legacy systems that require it.

## Experiments

1. **Decode a JWT**: Log in via the Flask app, copy the access token, and use
   `./scripts/decode-token.sh` to inspect all claims. Note the `groups` and
   `realm_access.roles` fields.

2. **Short token lifetime**: In Keycloak Admin, change the access token lifespan
   to 30 seconds. Log in, wait 30 seconds, and try to access a protected resource.

3. **Use an expired token**: Save a token, wait for it to expire, then try:
   ```bash
   curl -H "Authorization: Bearer <expired-token>" http://localhost:5000/api/userinfo
   ```

4. **Disable a user mid-session**: Log in as `bob`, then disable bob in the
   Keycloak Admin Console. Try to refresh the token or access resources.

5. **Add a custom claim**: In Keycloak, add a client mapper to include a custom
   `department` claim. Log in again and see it in the token.

6. **Token replay**: Copy a valid token and try using it from a different terminal
   session. Observe that it works (tokens are bearer tokens). This is why short
   lifetimes and TLS matter.

## Key Takeaways

- **Identity is the new perimeter**: In zero-trust, every request must prove
  identity. Keycloak (or any IdP) is the centralized authority for identity.

- **OIDC is the modern standard**: Use OIDC for new applications. It is simpler,
  JSON-based, and mobile-friendly. SAML is only for legacy integrations.

- **JWTs are self-contained**: The token itself contains the user's identity and
  permissions. Services can validate it without calling the IdP (if they have the
  public key).

- **Short-lived tokens reduce risk**: If a token is stolen, it expires quickly.
  Combine with refresh tokens for a good UX without long-lived access tokens.

- **oauth2-proxy pattern**: You can add authentication to any web application
  without modifying the application code. This is powerful for legacy apps.

- **MFA adds defense in depth**: Even if a password is compromised, the attacker
  still needs the second factor (TOTP, WebAuthn, etc.).

## Cleanup

```bash
make down
```

This removes all containers, networks, and volumes created by this lab.
