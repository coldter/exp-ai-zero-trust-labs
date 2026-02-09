# Lab 15: Incident Response & Break-Glass Drill

## What You'll Learn

- Incident response lifecycle: detect, triage, contain, eradicate, recover, post-mortem
- Break-glass emergency access with Vault (short-lived, heavily audited)
- Timed drills to measure your own detection-to-containment time
- Automated containment scripts (kill sessions, revoke tokens, isolate services)
- Post-incident timeline reconstruction from logs
- Runbook creation and testing

## Prerequisites

- Docker and Docker Compose
- curl, jq
- Basic familiarity with Vault (Lab 08 helps but not required)

## Architecture

```
 ┌──────────────────────────────────────────────────────────┐
 │                   Simulated Production                    │
 │                                                           │
 │  ┌─────────┐    ┌─────────┐    ┌──────────┐             │
 │  │  Auth    │───▶│   API   │───▶│ Database │             │
 │  │ Server   │    │ Service │    │ (Postgres)│             │
 │  └─────────┘    └─────────┘    └──────────┘             │
 │       │              │              │                     │
 │       ▼              ▼              ▼                     │
 │  ┌──────────────────────────────────────┐                │
 │  │        Centralized Logging (Loki)     │                │
 │  └──────────────────────────────────────┘                │
 │                                                           │
 │  ┌─────────┐    ┌──────────┐    ┌──────────┐            │
 │  │  Vault   │    │  Drill   │    │ Grafana  │            │
 │  │(break-   │    │  Timer   │    │(dashbrd) │            │
 │  │  glass)  │    │  Service │    │          │            │
 │  └─────────┘    └──────────┘    └──────────┘            │
 └──────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
make up           # Start the full environment
make drill-1      # Run Drill 1: Compromised Service Account
make drill-2      # Run Drill 2: Break-Glass Emergency Access
make drill-3      # Run Drill 3: Data Exfiltration Detection
make drill-score  # Show your drill scores
make down         # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Environment

```bash
make up
```

This starts:
- **auth-server**: Issues tokens, logs auth events
- **api-service**: REST API that checks tokens, logs access events
- **database**: PostgreSQL with sample data
- **vault**: Break-glass credentials (sealed by default)
- **loki + promtail**: Centralized log aggregation
- **grafana**: Dashboards for monitoring (http://localhost:3000, admin/admin)

### Step 2: Understand the Environment

Explore the "production" environment:

```bash
# Get a legitimate token
curl -s http://localhost:8080/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"alice","password":"alice123"}' | jq .

# Use the token to access the API
TOKEN=$(curl -s http://localhost:8080/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"alice","password":"alice123"}' | jq -r .token)

curl -s -H "Authorization: Bearer $TOKEN" \
  http://localhost:8081/api/users | jq .

# Check Grafana dashboard
echo "Open http://localhost:3000 (admin/admin)"
```

### Step 3: Run Drill 1 - Compromised Service Account

This drill simulates a service account making unusual API calls.

```bash
make drill-1
```

**Your objectives:**
1. The drill starts a timer and triggers anomalous behavior
2. Open Grafana and identify the anomaly (unusual endpoints, high frequency)
3. Identify which account is compromised
4. Run containment: `./scripts/contain.sh revoke-token <account>`
5. Verify the compromised token no longer works
6. The drill measures your detection + containment time

### Step 4: Run Drill 2 - Break-Glass Emergency Access

This drill simulates a critical service outage where normal access is unavailable.

```bash
make drill-2
```

**Your objectives:**
1. The API service is "down" - normal access doesn't work
2. Activate break-glass credentials from Vault
3. Use emergency access to diagnose and fix the issue
4. Verify enhanced audit logging is active during break-glass
5. Deactivate break-glass access when done
6. Review the audit trail

### Step 5: Run Drill 3 - Data Exfiltration Detection

This drill simulates an insider querying unusual amounts of data.

```bash
make drill-3
```

**Your objectives:**
1. An "insider" account starts making bulk data queries
2. Detect the exfiltration pattern in logs/dashboard
3. Isolate the user account
4. Preserve evidence (export relevant logs)
5. Measure how much data was accessed before detection

### Step 6: Review Your Scores

```bash
make drill-score
```

This shows your metrics for each drill:
- **MTTD** (Mean Time To Detect): How long until you noticed
- **MTTC** (Mean Time To Contain): How long until access was revoked
- **Completeness**: Did you perform all containment steps?

### Step 7: Write Your Runbooks

Use the templates in `runbooks/` to document your incident response procedures:

```bash
ls runbooks/
# template-compromised-account.md
# template-break-glass.md
# template-data-exfiltration.md
```

Fill these in based on your drill experience.

## Experiments

- Run the same drill 3 times - track your improvement in response time
- Try the drill with Grafana closed - rely only on CLI log queries
- Automate part of the containment, measure time improvement
- Reduce the break-glass token TTL to 60 seconds - can you still complete the task?
- Intentionally skip a containment step, observe the consequences
- Generate a post-mortem report using the template

## Key Takeaways

- **Assume breach**: The question isn't if, but when and how fast you respond
- **Drills build muscle memory**: Practice makes incident response faster
- **Break-glass must be audited**: Emergency access without logging is a liability
- **Metrics matter**: MTTD + MTTC = your incident exposure window
- **Automate containment**: Humans are slow; scripts are fast
- **Runbooks save time**: Document procedures before you need them

## Cleanup

```bash
make down
```
