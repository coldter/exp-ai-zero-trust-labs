# Lab 12: Observability Stack for Zero-Trust

## What You Will Learn

- Deploy a centralized logging stack with Loki and Promtail
- Collect metrics with Prometheus from zero-trust services
- Build pre-provisioned Grafana dashboards for auth events, access patterns, and security alerts
- Write alert rules for failed authentication, impossible travel, and privilege escalation
- Correlate authentication events with access events to identify suspicious patterns
- Generate and analyze structured JSON logs with correlation IDs
- Understand log retention policies and alert fatigue management

## Prerequisites

- Docker and Docker Compose v2
- Labs 01-02 completed (understanding of CA and IdP concepts)
- curl and jq installed

## Architecture

```
+-------------------+     +-------------------+     +-------------------+
|  Event Generator  |     |    Promtail       |     |      Loki         |
|  (auth/access     |---->|  (log collector)  |---->|  (log storage)    |
|   JSON logs)      |     |                   |     |                   |
+-------------------+     +-------------------+     +--------+----------+
        |                                                    |
        | metrics                                            |
        v                                                    v
+-------------------+                            +-------------------+
|   Prometheus      |--------------------------->|    Grafana        |
|  (metrics store)  |                            | - Auth Overview   |
+-------------------+                            | - Access Patterns |
        |                                        | - Security Alerts |
        v                                        +-------------------+
+-------------------+
|  Alertmanager     |
| (alert routing)   |
+-------------------+
```

## Quick Start

```bash
make up        # Start the full observability stack
make test      # Verify all services are healthy and data is flowing
make down      # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Observability Stack

```bash
make up
```

This brings up Grafana, Loki, Promtail, Prometheus, Alertmanager, and an event
generator that produces structured auth/access logs.

### Step 2: Explore the Pre-Built Dashboards

Open Grafana at http://localhost:3000 (admin/admin).

Three dashboards are pre-provisioned:
- **Auth Overview** -- login successes, failures, MFA usage, session lifecycle
- **Access Patterns** -- API calls by service, user, and resource
- **Security Alerts** -- anomaly detection, brute force, impossible travel

### Step 3: Query Loki for Auth Events

Open the Explore view in Grafana and select the Loki datasource. Try these
LogQL queries:

```logql
# All failed login attempts
{job="event-generator"} |= "auth_failure"

# Privilege escalation events
{job="event-generator"} | json | event_type="privilege_change"

# Events for a specific user
{job="event-generator"} | json | user="alice"
```

### Step 4: Generate Normal Traffic

```bash
make generate-traffic
```

Watch the dashboards update in real time. Normal traffic includes routine logins,
API calls, and session management.

### Step 5: Generate Attack Traffic

```bash
make trigger-alert
```

This simulates:
- Brute force login attempts (100+ failed logins in 5 minutes)
- Impossible travel (login from two distant cities within minutes)
- Privilege escalation (user suddenly gains admin access)

### Step 6: Watch Alerts Fire

Open Alertmanager at http://localhost:9093 and observe alerts appearing.
In Grafana, check the Security Alerts dashboard for visual indicators.

### Step 7: Correlate Events

In the Auth Overview dashboard, find a suspicious login. Copy the
`correlation_id` and search for all related events:

```logql
{job="event-generator"} | json | correlation_id="<id>"
```

This shows the full chain: authentication -> session creation -> resource access.

### Step 8: Create a Custom Alert

Edit `configs/alert-rules.yml` to add a new alert rule, then restart
Prometheus:

```bash
docker compose restart prometheus
```

## Experiments

1. **Brute force detection**: Run `make trigger-alert` and time how quickly
   the alert fires. Check Alertmanager at http://localhost:9093.

2. **Impossible travel**: Watch the Security Alerts dashboard for the
   impossible travel panel after generating attack traffic.

3. **Privilege escalation query**: In Loki, query for all privilege change
   events in the last hour.

4. **Blind spot test**: Stop Promtail (`docker compose stop promtail`), then
   generate attack traffic. How would you detect the attack without logs?

5. **Custom dashboard**: Create a new Grafana dashboard panel that shows
   the ratio of failed to successful logins over time.

6. **Retention test**: Change the Loki retention period in `configs/loki-config.yml`
   to 1h, restart Loki, and observe old logs disappearing.

## Key Takeaways

- **You cannot secure what you cannot see.** Observability is not optional in
  zero-trust -- it is a core pillar.
- **Structured JSON logging** with correlation IDs enables event correlation
  across services, which is critical for detecting lateral movement.
- **Alert rules must be tuned** to avoid fatigue. A threshold of 5 failed
  logins is noisy; 50 in 5 minutes from the same IP is meaningful.
- **Impossible travel detection** is a high-confidence signal -- a user cannot
  physically be in two distant locations within minutes.
- **Baseline behavior** is essential. You need to know what normal looks like
  before you can detect anomalies.
- **Log retention** must balance compliance needs with cost. Retain security
  logs longer than operational logs.

## Cleanup

```bash
make down
```

This removes all containers, volumes, and networks created by the lab.
