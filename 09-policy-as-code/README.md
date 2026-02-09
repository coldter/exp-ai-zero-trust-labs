# Lab 09: Policy-as-Code with Open Policy Agent

## What You Will Learn

- Why policy-as-code matters: version-controlled, testable, reviewable, auditable
- Decoupled authorization: applications delegate auth decisions to OPA
- Rego language basics: rules, data, input, output
- RBAC (Role-Based Access Control) policies in Rego
- ABAC (Attribute-Based Access Control) policies in Rego
- Time-based access control (business hours, maintenance windows)
- Policy testing with `opa test`
- Policy bundles: package and distribute policies
- GitOps workflow for policy deployment

## Prerequisites

- Labs 01-02 completed (understanding of identity and authentication)
- Docker and Docker Compose v2
- `curl` and `jq` installed
- `make` installed

## Architecture

```
 +--------------------------------------------------------------+
 |                       Docker Network                          |
 |                                                               |
 |  +---------+     +-----------+     +-----+     +----------+  |
 |  |         | 1.  |           | 2.  |     | 3.  |          |  |
 |  |  User   |---->| Sample    |---->| OPA |<----| Nginx    |  |
 |  | (curl)  |     | API (Py)  |     |     |     | Bundle   |  |
 |  |         |     |           |     |     |     | Server   |  |
 |  +---------+     +-----------+     +-----+     +----------+  |
 |                    :8080            :8181         :8888       |
 |                                                               |
 |  Flow:                                                        |
 |  1. User sends request to API with auth context               |
 |  2. API asks OPA: "Is this allowed?"                          |
 |  3. OPA evaluates Rego policies (loaded from bundle server)   |
 |  4. OPA returns allow/deny decision                           |
 |  5. API enforces the decision                                 |
 +--------------------------------------------------------------+
```

## Quick Start

```bash
make up        # Start OPA, sample API, and bundle server
make test      # Run automated verification
make down      # Tear everything down
```

## Step-by-Step Guide

### Step 1: Write Your First Rego Policy

Look at `policies/rbac.rego`. This defines role-based access control:

```rego
# Admin can do everything
# Developer can read and write
# Viewer can only read
```

### Step 2: Test Policies Locally

```bash
make test-policy
```

This runs `opa test` against all policies in `policies/` including the
test files in `policies/tests/`.

### Step 3: Start OPA Server and Query It

```bash
make up

# Query OPA directly: can admin read documents?
curl -s -X POST http://localhost:8181/v1/data/authz/allow \
  -d '{"input": {"user": "alice", "role": "admin", "action": "read", "resource": "documents"}}' | jq .

# Can a viewer delete documents? (should be denied)
curl -s -X POST http://localhost:8181/v1/data/authz/allow \
  -d '{"input": {"user": "bob", "role": "viewer", "action": "delete", "resource": "documents"}}' | jq .
```

### Step 4: Use the Sample API

The sample API checks OPA before every operation:

```bash
# Allowed: admin reads documents
curl -s http://localhost:8080/api/documents \
  -H "X-User: alice" -H "X-Role: admin" -H "X-Action: read" | jq .

# Denied: viewer tries to delete
curl -s http://localhost:8080/api/documents \
  -H "X-User: bob" -H "X-Role: viewer" -H "X-Action: delete" | jq .
```

### Step 5: RBAC Policy (Roles -> Permissions -> Resources)

```bash
# Test different roles
for role in admin developer viewer; do
  for action in read write delete; do
    RESULT=$(curl -s -X POST http://localhost:8181/v1/data/authz/allow \
      -d "{\"input\": {\"user\": \"test\", \"role\": \"$role\", \"action\": \"$action\", \"resource\": \"documents\"}}" | jq -r .result)
    echo "$role / $action -> $RESULT"
  done
done
```

### Step 6: ABAC Policy (Attributes)

ABAC considers attributes beyond just role: department, project, sensitivity.

```bash
# Finance user accessing finance data (allowed)
curl -s -X POST http://localhost:8181/v1/data/abac/allow \
  -d '{"input": {"user": "carol", "department": "finance", "action": "read", "resource": {"type": "report", "department": "finance", "sensitivity": "internal"}}}' | jq .

# Engineering user accessing finance data (denied)
curl -s -X POST http://localhost:8181/v1/data/abac/allow \
  -d '{"input": {"user": "dave", "department": "engineering", "action": "read", "resource": {"type": "report", "department": "finance", "sensitivity": "confidential"}}}' | jq .
```

### Step 7: Time-Based Access

```bash
# Check if access is allowed at the current time
curl -s -X POST http://localhost:8181/v1/data/timebased/allow \
  -d '{"input": {"user": "alice", "role": "developer", "action": "deploy"}}' | jq .
```

### Step 8: Build a Policy Bundle

```bash
make build-bundle
```

Bundles package policies for distribution. OPA can fetch bundles from an
HTTP server, enabling GitOps workflows.

### Step 9: GitOps Simulation

```bash
bash scripts/simulate-gitops.sh
```

This simulates the GitOps flow:
1. Modify a policy file
2. Run tests (must pass)
3. Build a new bundle
4. OPA automatically picks up the new bundle

### Step 10: Evaluate Policies with `opa eval`

```bash
make eval-policy
```

## Experiments

1. **Business hours policy**: Access only allowed 9-5 UTC (check `policies/time_based.rego`)

2. **Device posture**: Write a policy that denies access if device is unhealthy:
   ```bash
   curl -s -X POST http://localhost:8181/v1/data/authz/allow \
     -d '{"input": {"user": "alice", "role": "admin", "action": "read", "resource": "documents", "device_posture": "unhealthy"}}' | jq .
   ```

3. **Break a test**: Edit a policy, run `make test-policy`, see the failure

4. **Add a role without restart**: Update the bundle, OPA picks it up live

5. **Benchmark OPA**: Policy decisions take microseconds:
   ```bash
   time for i in $(seq 1 100); do
     curl -s -X POST http://localhost:8181/v1/data/authz/allow \
       -d '{"input": {"user": "alice", "role": "admin", "action": "read", "resource": "documents"}}' > /dev/null
   done
   ```

6. **Conflicting policies**: Write two rules that contradict each other,
   observe OPA's evaluation behavior

## Key Takeaways

- **Policy-as-code** makes authorization version-controlled, testable, and auditable
- **Decoupled authorization**: OPA separates policy decisions from application logic
- **Rego** is purpose-built for policy: declarative, safe, and fast
- **RBAC** maps roles to permissions; **ABAC** uses arbitrary attributes
- **Policy testing** catches authorization bugs before deployment
- **Bundles** enable GitOps: change policy via PR, test, deploy automatically
- **OPA is fast**: decisions in microseconds, suitable for every API call

## Cleanup

```bash
make down
```
