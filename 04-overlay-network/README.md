# Lab 04: Overlay Network with Headscale & ACLs

Deploy an open-source Tailscale control plane (Headscale) and connect multiple
nodes into an overlay network. Then apply increasingly restrictive ACL policies
to demonstrate zero-trust network segmentation.

## What You Will Learn

- Set up Headscale as an open-source Tailscale coordination server
- Register Tailscale client nodes to the overlay network
- Understand the 100.64.0.0/10 CGNAT address range used by the overlay
- Write ACL policies: default-deny, group-based, tag-based
- Configure a subnet router to bridge the overlay with a private network
- See how the coordination server distributes keys (not data)

## Prerequisites

- Completed Lab 03 (WireGuard Fundamentals) -- understanding of WireGuard tunnels
- Docker and Docker Compose v2
- `curl` and `jq` installed on the host

## Architecture

```
                     ┌────────────────────┐
                     │     Headscale      │
                     │ Coordination Server│
                     │   (key exchange,   │
                     │    ACL enforcement) │
                     └─────────┬──────────┘
                               │  Control plane
              ┌────────────────┼────────────────┐
              │                │                │
     ┌────────┴───┐   ┌───────┴────┐   ┌───────┴────┐
     │  client-1  │   │  client-2  │   │  client-3  │
     │ (dev team) │   │ (ops team) │   │  (service) │
     │ 100.64.0.x │   │ 100.64.0.x │   │ 100.64.0.x │
     └────────────┘   └────────────┘   └────────┬───┘
                                                 │ Subnet router
                                        ┌────────┴───────┐
                                        │ Private Network │
                                        │  192.168.50.0/24│
                                        │  ┌───────────┐  │
                                        │  │ web-app   │  │
                                        │  │ (nginx)   │  │
                                        │  └───────────┘  │
                                        └────────────────-┘

  Data plane: direct WireGuard tunnels between clients (peer-to-peer).
  Control plane only: Headscale distributes keys, maps, and ACLs.
```

## Quick Start

```bash
make up          # Start Headscale + clients + private services
make test        # Verify overlay connectivity and ACLs
make down        # Tear everything down
```

## Step-by-Step Guide

### Step 1: Start the Headscale Server

```bash
make up
```

This brings up Headscale, three Tailscale client nodes, a subnet router,
and a private web service. The init script automatically:
- Creates a Headscale user
- Generates auth keys
- Registers all nodes

### Step 2: Check Node Registration

```bash
make show-status
```

You should see all three clients and the subnet router registered with
Headscale. Each gets an IP in the 100.64.0.0/10 range.

```bash
# From the host, query Headscale directly
docker exec headscale headscale nodes list
```

### Step 3: Verify Overlay Connectivity

All nodes can initially reach each other (before ACLs):

```bash
# client-1 pings client-2 via the overlay
docker exec client-1 tailscale ping client-2
docker exec client-1 tailscale ping client-3

# Check Tailscale status from any node
docker exec client-1 tailscale status
```

### Step 4: Apply Default-Deny ACL

Apply a strict default-deny policy -- no node can reach any other:

```bash
make apply-acl POLICY=default-deny
```

Now test:

```bash
# These should FAIL
docker exec client-1 tailscale ping --timeout 5s client-2 || echo "Blocked!"
```

### Step 5: Apply Group-Based ACL

Allow the "dev" group to reach "services" but not "ops":

```bash
make apply-acl POLICY=group-based
```

Test selective access:

```bash
# dev (client-1) -> service (client-3): SHOULD WORK
docker exec client-1 tailscale ping client-3

# dev (client-1) -> ops (client-2): SHOULD FAIL
docker exec client-1 tailscale ping --timeout 5s client-2 || echo "Blocked!"

# ops (client-2) -> service (client-3): SHOULD WORK
docker exec client-2 tailscale ping client-3
```

### Step 6: Apply Tag-Based ACL

Tag nodes by function instead of user group:

```bash
make apply-acl POLICY=tag-based
```

### Step 7: Set Up Subnet Router

The subnet-router container advertises the private network (192.168.50.0/24)
to the overlay, allowing overlay clients to reach the private web-app:

```bash
# From client-1, access the private web service through the subnet router
docker exec client-1 curl -s http://192.168.50.10:80
```

### Step 8: Verify ACLs Block Unauthorized Subnet Access

With the right ACL policy, only authorized clients can reach the private
subnet through the router.

## Experiments

1. **Switch between ACL files**: Use `make apply-acl POLICY=<name>` and observe
   how connectivity changes in real time.

2. **Silent rejection**: Try to access a blocked service. Tailscale/WireGuard
   drops packets silently -- no ICMP unreachable, no RST.

3. **Tag a node**: Assign tags via Headscale and write tag-based policies.
   Tags decouple access control from user identity.

4. **Remove a node**: Deregister a node and verify it can no longer participate
   in the overlay.

5. **Kill Headscale**: Stop the coordination server. Existing tunnels should
   survive (data plane is peer-to-peer). New nodes cannot join.

6. **Inspect the control plane**: Run `tailscale debug netmap` inside a client
   to see what the coordination server distributes.

## Key Takeaways

- **Coordination server is control plane only**: Headscale distributes public
  keys, node maps, and ACL policies. The actual data flows peer-to-peer over
  WireGuard tunnels.
- **100.64.0.0/10 CGNAT range**: every overlay node gets a stable IP regardless
  of its physical location or NAT situation.
- **ACL syntax**: rules specify `src`, `dst`, `action`, and optionally `proto`
  and `ports`. The default behavior when no ACL file is present is allow-all
  -- dangerously permissive.
- **Default-deny is essential**: in zero-trust, start with deny-all and
  explicitly allow required flows.
- **Tags vs groups**: groups are user-centric, tags are workload-centric.
  Tags let you write policies about what a machine does, not who owns it.
- **Subnet routers**: bridge the overlay into existing networks without
  installing an agent on every host in the target network.

## Cleanup

```bash
make down
make clean
```
