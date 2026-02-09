# Lab 11: Microsegmentation and Blast Radius

## What You Will Learn

- Why flat networks are dangerous: one breach = full access
- Microsegmentation: every service in its own security zone
- Default-deny networking: nothing talks unless explicitly allowed
- Blast radius: measuring what an attacker can reach from a compromised service
- East-west traffic: lateral movement is the real danger
- How Docker network isolation provides microsegmentation
- Comparing flat (insecure) vs. segmented (secure) architectures
- Defense in depth: network policies + application-level auth

## Prerequisites

- Docker and Docker Compose v2
- `curl` and `jq` installed
- `make` installed
- Basic understanding of networking (TCP, ports, DNS)

## Architecture

### Flat Network (INSECURE)

```
 +-------------------------------------------------------+
 |                ONE FLAT NETWORK                        |
 |                                                        |
 |  +----------+  +----------+  +-----------+             |
 |  | frontend |  |   api-   |  |   user-   |             |
 |  |  :80     |  | gateway  |  |  service  |             |
 |  +----------+  |  :8080   |  |   :8081   |             |
 |                 +----------+  +-----------+             |
 |  +----------+  +----------+  +-----------+             |
 |  | attacker |  | payment- |  | database  |             |
 |  | (curl,nc)|  | service  |  | (postgres)|             |
 |  +----------+  |  :8082   |  |   :5432   |             |
 |                 +----------+  +-----------+             |
 |                                                        |
 |  ALL services can reach ALL other services!            |
 |  Attacker compromises one -> accesses everything       |
 |  Blast radius: 100%                                    |
 +-------------------------------------------------------+
```

### Segmented Network (SECURE)

```
 +----------------------------------------------------------+
 | ISOLATED NETWORKS                                         |
 |                                                           |
 |  [frontend-net]    [gateway-net]     [backend-net]        |
 |  +-----------+     +----------+      +-----------+        |
 |  | frontend  |---->|   api-   |----->|   user-   |        |
 |  |   :80     |     | gateway  |      |  service  |-----+  |
 |  +-----------+     |  :8080   |      |   :8081   |     |  |
 |                    +----------+      +-----------+     |  |
 |  [attacker-net]         |                              |  |
 |  +-----------+          |        [payment-net]         |  |
 |  | attacker  |          +------->+-----------+         |  |
 |  | (curl,nc) |                   | payment-  |---+     |  |
 |  +-----------+                   | service   |   |     |  |
 |  Can ONLY reach                  |   :8082   |   |     |  |
 |  frontend!                       +-----------+   |     |  |
 |                                                  |     |  |
 |                    [db-net]                       |     |  |
 |                    +-----------+                  |     |  |
 |                    | database  |<-----------------+-----+ |
 |                    | (postgres)|                          |
 |                    |   :5432   |                          |
 |                    +-----------+                          |
 |                                                           |
 |  Attacker can ONLY reach frontend.                        |
 |  Blast radius: 20% (1 out of 5 services)                 |
 +----------------------------------------------------------+
```

## Quick Start

```bash
# Run the flat (insecure) version and see the attack
make up-flat
make attack-flat

# Run the segmented (secure) version and see the containment
make up-segmented
make attack-segmented

# Compare blast radius
make show-blast-radius

# Clean up
make down
```

## Step-by-Step Guide

### Step 1: Deploy the Flat Network

```bash
make up-flat
```

All 5 services + the attacker container are on a single Docker network.

### Step 2: Lateral Movement Attack (Flat Network)

```bash
make attack-flat
```

From the attacker container, scan and connect to every service.
The attacker can:
- Access the frontend directly
- Bypass the API gateway and hit backend services
- Connect to the database and read data
- Reach the payment service

**Blast radius: 5/5 services = 100%**

### Step 3: Deploy the Segmented Network

```bash
make down
make up-segmented
```

Now each service pair communicates over isolated Docker networks.

### Step 4: Lateral Movement Attack (Segmented Network)

```bash
make attack-segmented
```

The attacker is on a network that only includes the frontend.
Attempts to reach other services fail -- they are on different networks.

**Blast radius: 1/5 services = 20%**

### Step 5: Compare Blast Radius

```bash
make show-blast-radius
```

This generates a before/after comparison showing the dramatic
reduction in attack surface.

## Experiments

1. **API gateway to database**: In segmented mode, try connecting from
   api-gateway to the database directly (should fail -- it must go through
   user-service or payment-service).

2. **Default deny**: Add a new service container and don't attach it to any
   network. It can't talk to anything -- that's default deny!

3. **DNS discovery across segments**: Try to resolve service names from the
   attacker container in segmented mode.

4. **tcpdump proof**: Use tcpdump to verify traffic is actually blocked:
   ```bash
   docker exec attacker tcpdump -i any -c 5
   ```

5. **Calculate blast radius for different scenarios**:
   - What if api-gateway is compromised?
   - What if user-service is compromised?

6. **Data exfiltration**: Try to exfiltrate data from payment-service in
   both flat and segmented modes.

## Key Takeaways

- **Flat networks** give attackers free lateral movement after initial compromise
- **Microsegmentation** limits blast radius by isolating services into zones
- **Default deny** means new services can't communicate until explicitly allowed
- **Blast radius** measures the percentage of services reachable from a compromise point
- **East-west traffic** (service-to-service) is where most damage happens
- **Defense in depth** combines network segmentation with application-level auth
- Start with **coarse zones** and refine over time

## Cleanup

```bash
make down
```
