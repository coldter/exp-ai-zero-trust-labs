# Lab 14: Hybrid Cloud Bridge (Local-to-Cloud)

Simulate a hybrid cloud environment entirely in Docker -- an on-premises
network and a cloud network that cannot communicate directly. Then bridge
them with a Headscale overlay, subnet routers, split DNS, and ACL-controlled
cross-site access.

## What You Will Learn

- Simulate isolated on-prem and cloud networks using Docker
- Bridge separate networks using overlay subnet routers
- Configure split DNS with CoreDNS for cross-site name resolution
- Apply ACLs to control which traffic crosses the bridge
- Set up redundant subnet routers for failover
- Understand the tradeoffs of overlay vs dedicated interconnects

## Prerequisites

- Completed Lab 04 (Overlay Network with Headscale)
- Docker and Docker Compose v2
- `curl` and `jq` installed on the host

## Architecture

```
  ON-PREMISES (10.100.0.0/24)            CLOUD (10.200.0.0/24)
  ┌────────────────────────┐             ┌────────────────────────┐
  │  ┌──────────┐          │             │          ┌──────────┐  │
  │  │ onprem-  │          │             │          │  cloud-  │  │
  │  │  app     │          │             │          │   app    │  │
  │  │ (nginx)  │          │             │          │ (nginx)  │  │
  │  └──────────┘          │             │          └──────────┘  │
  │  ┌──────────┐          │             │          ┌──────────┐  │
  │  │ onprem-  │          │             │          │  cloud-  │  │
  │  │ client   ├──┐       │             │       ┌──┤  client  │  │
  │  │(tailscale│  │       │             │       │  │(tailscale│  │
  │  └──────────┘  │       │             │       │  └──────────┘  │
  │  ┌──────────┐  │       │             │       │  ┌──────────┐  │
  │  │ onprem-  │  │       │             │       │  │  cloud-  │  │
  │  │ router   ├──┤       │             │       ├──┤  router  │  │
  │  │(subnet   │  │       │             │       │  │(subnet   │  │
  │  │ router)  │  │       │             │       │  │ router)  │  │
  │  └──────────┘  │       │             │       │  └──────────┘  │
  │  ┌──────────┐  │       │             │       │  ┌──────────┐  │
  │  │ coredns  │  │       │             │       │  │ cloud-   │  │
  │  │(split DNS│  │       │             │       │  │ router-2 │  │
  │  └──────────┘  │       │             │       │  │(failover)│  │
  └────────────────┼───────┘             └───────┼──┴──────────┘  │
                   │                             │                │
              ┌────┴─────────────────────────────┴────┐           │
              │          Headscale Overlay             │           │
              │     (WireGuard tunnels over            │           │
              │      headscale-net: 172.30.0.0/24)     │           │
              │                                        │           │
              │         ┌──────────────┐               │           │
              │         │  Headscale   │               │           │
              │         │   Server     │               │           │
              │         └──────────────┘               │           │
              └────────────────────────────────────────┘           │
                                                                   │
  Cross-site traffic:                                              │
    onprem-client -> onprem-router -> overlay -> cloud-router -> cloud-app
```

## Quick Start

```bash
make up              # Start all containers (on-prem + cloud + overlay)
make test            # Verify cross-site connectivity
make down            # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Isolated Networks

```bash
make up
```

This starts:
- On-prem network (10.100.0.0/24): onprem-app, onprem-client, onprem-router, coredns
- Cloud network (10.200.0.0/24): cloud-app, cloud-client, cloud-router, cloud-router-2
- Headscale overlay (172.30.0.0/24): coordination server

### Step 2: Verify Networks Are Isolated

Before the overlay connects them, the two networks cannot communicate:

```bash
# This should FAIL -- different Docker networks, no route
docker exec onprem-client ping -c 2 -W 3 10.200.0.10 || echo "Cannot reach cloud (expected)"
docker exec cloud-client ping -c 2 -W 3 10.100.0.10 || echo "Cannot reach on-prem (expected)"
```

### Step 3: Verify Overlay Connectivity

The init scripts register all Tailscale clients with Headscale and set up
subnet routes. Check overlay status:

```bash
make show-network
docker exec onprem-client tailscale status
```

Overlay clients can reach each other:

```bash
docker exec onprem-client tailscale ping cloud-client
```

### Step 4: Test Cross-Site Access via Subnet Router

The subnet routers advertise their local networks to the overlay. From
the on-prem client, access the cloud app:

```bash
# Access cloud-app (10.200.0.10) from on-prem via overlay + subnet router
docker exec onprem-client curl -s http://10.200.0.10:80
```

And vice versa:

```bash
# Access onprem-app (10.100.0.10) from cloud via overlay + subnet router
docker exec cloud-client curl -s http://10.100.0.10:80
```

### Step 5: Configure Split DNS

CoreDNS on the on-prem side resolves `*.cloud.internal` names by forwarding
to the cloud network through the overlay:

```bash
# Resolve a cloud service name from on-prem
docker exec onprem-client dig @10.100.0.53 cloud-app.cloud.internal

# Use it to access the service
docker exec onprem-client curl -s http://cloud-app.cloud.internal:80
```

### Step 6: Apply Cross-Site ACLs

Restrict which traffic can cross the bridge:

```bash
# View current policy
cat configs/acl-policies/cross-site.json

# Apply it
make apply-acl
```

### Step 7: Test Failover

The cloud side has two subnet routers. Kill the primary and verify
traffic fails over to the secondary:

```bash
make failover-test
```

This script:
1. Verifies cross-site connectivity through the primary router
2. Stops the primary router
3. Waits for failover
4. Verifies connectivity through the secondary router
5. Restarts the primary

### Step 8: Measure Latency Paths

```bash
# Direct Docker network (baseline)
docker exec onprem-client ping -c 5 10.100.0.10 | tail -1

# Through overlay (peer-to-peer WireGuard)
docker exec onprem-client tailscale ping cloud-client

# Through overlay + subnet router (cross-site)
docker exec onprem-client ping -c 5 10.200.0.10 | tail -1
```

## Experiments

1. **Kill Headscale**: Stop the coordination server. Existing tunnels survive
   for a while (data plane is peer-to-peer). Try: `docker stop headscale`.

2. **Change ACLs**: Block cross-site traffic and verify immediately.

3. **Direct access attempt**: Try reaching cloud services without going
   through the overlay -- it should be impossible (different Docker networks).

4. **Both routers down**: Stop both cloud subnet routers. Cross-site access
   fails completely. This shows the dependency on the bridge.

5. **Bidirectional subnet routing**: The on-prem router also advertises
   10.100.0.0/24. Verify cloud clients can reach on-prem services.

6. **DNS cache poisoning**: What happens if CoreDNS returns a wrong IP?
   The overlay ACLs should still block unauthorized access.

## Key Takeaways

- **Hybrid cloud is the norm**: most organizations run workloads in multiple
  locations. Overlay networks simplify connectivity without complex VPN
  configurations.
- **Subnet routers bridge without agents**: you do not need a Tailscale
  agent on every host. A single subnet router per site bridges the entire
  local network to the overlay.
- **Split DNS resolves names correctly**: CoreDNS forwards queries for
  cloud domains through the overlay, so on-prem hosts use familiar names.
- **IP forwarding and NAT**: subnet routers need `ip_forward=1` and may
  need source NAT to masquerade traffic from the overlay.
- **Failover with redundant routers**: running two subnet routers on the
  same site provides high availability. If one fails, the overlay routes
  through the other.
- **ACLs at the overlay level**: even though subnet routers bridge entire
  networks, ACL policies can restrict which overlay nodes are allowed to
  use those routes.
- **Cost/latency tradeoff**: overlay networks add encryption overhead and
  an extra hop through subnet routers. Dedicated interconnects (AWS Direct
  Connect, GCP Interconnect) offer lower latency at higher cost.

## Optional: Extend to Real Cloud

This lab runs entirely in Docker. To extend it to a real cloud environment:

1. Deploy a small VM on AWS/GCP free tier
2. Install Tailscale and connect to your Headscale server
3. Run `tailscale up --advertise-routes=<VPC-CIDR>`
4. Approve the route in Headscale
5. Access cloud VPC resources from your local machine via the overlay

This is documented but not required for the lab.

## Cleanup

```bash
make down
make clean
```
