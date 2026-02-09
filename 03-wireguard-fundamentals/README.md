# Lab 03: WireGuard Mesh Network from Scratch

Build encrypted WireGuard tunnels in three topologies -- point-to-point,
full mesh, and hub-and-spoke -- to understand the cryptokey routing table
that underpins modern overlay networks.

## What You Will Learn

- Generate WireGuard keypairs and configure tunnels manually
- Understand the Curve25519 / ChaCha20-Poly1305 / BLAKE2s cryptographic stack
- Build and compare three topologies: point-to-point, full mesh, hub-and-spoke
- Use the cryptokey routing table (AllowedIPs) to control traffic flow
- Verify encryption with packet captures
- Observe WireGuard's 1-RTT handshake and silent key rejection

## Prerequisites

- Completed Lab 01 (Certificate Authority) -- conceptual only, not a hard dependency
- Docker and Docker Compose v2
- `wireguard-tools` installed on your host (for reference; all work happens inside containers)
- Basic familiarity with IP networking and subnets

## Architecture

### Point-to-Point (2 peers)

```
  ┌─────────┐         WireGuard Tunnel         ┌─────────┐
  │ peer-a  │◄─────────────────────────────────►│ peer-b  │
  │ 10.0.0.1│  UDP 51820        UDP 51820       │ 10.0.0.2│
  └─────────┘                                   └─────────┘
  wg-net: 172.20.0.10                          wg-net: 172.20.0.11
```

### Full Mesh (4 peers)

```
  ┌──────────┐───────────────────────┌──────────┐
  │  peer-a  │                       │  peer-b  │
  │ 10.0.0.1 │                       │ 10.0.0.2 │
  └──────────┘                       └──────────┘
       │  ╲                         ╱  │
       │    ╲                     ╱    │
       │      ╲                 ╱      │
       │        ╲             ╱        │
       │          ╲         ╱          │
       │            ╲     ╱            │
  ┌──────────┐───────────────────┌──────────┐
  │  peer-c  │                   │   hub    │
  │ 10.0.0.3 │                   │ 10.0.0.4 │
  └──────────┘                   └──────────┘

  Every peer has a direct tunnel to every other peer.
```

### Hub-and-Spoke

```
                    ┌──────────┐
                    │   hub    │
                    │ 10.0.0.4 │
                    └──────────┘
                   ╱      │      ╲
                 ╱        │        ╲
               ╱          │          ╲
  ┌──────────┐    ┌──────────┐    ┌──────────┐
  │  peer-a  │    │  peer-b  │    │  peer-c  │
  │ 10.0.0.1 │    │ 10.0.0.2 │    │ 10.0.0.3 │
  └──────────┘    └──────────┘    └──────────┘

  All traffic routes through the hub.
```

## Quick Start

```bash
make up          # Start the WireGuard containers
make test        # Verify all peers can ping each other
make down        # Tear everything down
```

## Step-by-Step Guide

### Step 1: Generate WireGuard Keypairs

Generate a private/public keypair for every peer:

```bash
make gen-keys
```

This runs `scripts/gen-keys.sh`, which creates keypairs under `configs/keys/`.
You can inspect the keys:

```bash
cat configs/keys/peer-a.key        # private key (keep secret!)
cat configs/keys/peer-a.pub        # public key (share with peers)
```

Manually, the commands are:

```bash
wg genkey | tee privatekey | wg pubkey > publickey
```

### Step 2: Start Point-to-Point Tunnel (2 peers)

By default the lab starts in **full-mesh** mode. To start with point-to-point:

```bash
make topology-p2p
make up
```

Verify the tunnel:

```bash
# Check WireGuard interface status
docker exec peer-a wg show
docker exec peer-b wg show

# Ping across the tunnel
docker exec peer-a ping -c 3 10.0.0.2
docker exec peer-b ping -c 3 10.0.0.1
```

### Step 3: Verify Encryption with tcpdump

Capture traffic on the underlay network to prove it is encrypted:

```bash
# In one terminal, capture traffic
docker exec peer-a tcpdump -i eth0 -c 10 udp port 51820 -w /tmp/capture.pcap &

# In another terminal, send pings
docker exec peer-b ping -c 5 10.0.0.1

# The captured traffic is encrypted UDP -- you will NOT see ICMP packets
docker exec peer-a tcpdump -r /tmp/capture.pcap
```

### Step 4: Expand to Full Mesh

Switch to the full mesh topology where all 4 peers connect to each other:

```bash
make down
make topology-full
make up
```

Every peer can now ping every other peer directly:

```bash
docker exec peer-a ping -c 2 10.0.0.2   # peer-b
docker exec peer-a ping -c 2 10.0.0.3   # peer-c
docker exec peer-a ping -c 2 10.0.0.4   # hub
docker exec peer-c ping -c 2 10.0.0.2   # peer-c -> peer-b (direct)
```

Check handshakes:

```bash
make show-mesh
```

### Step 5: Reconfigure to Hub-and-Spoke

In hub-and-spoke, all traffic flows through the hub node. Spoke-to-spoke
traffic is forwarded by the hub.

```bash
make down
make topology-hub-spoke
make up
```

Now peer-a can reach peer-b, but the traffic is relayed through the hub:

```bash
docker exec peer-a ping -c 2 10.0.0.2   # routed through hub
docker exec peer-a ping -c 2 10.0.0.4   # direct to hub
```

### Step 6: Compare Latency

```bash
# Full mesh: direct peer-to-peer
make down && make topology-full && make up
docker exec peer-a ping -c 10 10.0.0.2 | tail -1

# Hub-and-spoke: relayed through hub
make down && make topology-hub-spoke && make up
docker exec peer-a ping -c 10 10.0.0.2 | tail -1
```

Hub-and-spoke adds an extra hop, increasing latency.

## Experiments

1. **Prove encryption**: Run `tcpdump` on the Docker network while pinging
   across a WireGuard tunnel. You will see encrypted UDP, never plaintext ICMP.

2. **Remove a peer's key**: Delete a peer's public key from another peer's
   config and reload. The removed peer can no longer communicate -- WireGuard
   silently drops packets from unknown keys.

3. **Change AllowedIPs**: Modify `AllowedIPs` for a peer and observe how the
   routing table changes. WireGuard uses public keys as the routing index.

4. **Simulate offline peer**: Stop one container (`docker stop peer-c`) and
   observe how other peers handle the missing handshake. Restart it and watch
   the handshake re-establish automatically.

5. **Wrong key rejection**: Generate a new keypair and configure it on only
   one side. WireGuard will silently drop all traffic -- no error, no
   response. This is by design (stealth).

6. **Measure overhead**: Install `iperf3` and measure throughput with and
   without WireGuard:
   ```bash
   docker exec peer-b iperf3 -s &
   docker exec peer-a iperf3 -c 10.0.0.2       # through WireGuard
   docker exec peer-a iperf3 -c 172.20.0.11     # direct Docker network
   ```

## Key Takeaways

- **WireGuard is simple**: ~4,000 lines of code vs hundreds of thousands for
  IPsec or OpenVPN. Smaller attack surface, easier to audit.
- **Cryptokey routing**: each peer is identified by its public key, and
  `AllowedIPs` serves as the routing table. Public key = identity.
- **1-RTT handshake**: WireGuard establishes a session in a single round trip
  using the Noise protocol framework (IK pattern).
- **UDP transport**: avoids the TCP-over-TCP meltdown problem that plagues
  OpenVPN in TCP mode.
- **NAT traversal**: persistent keepalive packets maintain UDP port mappings
  through NAT devices.
- **Cryptographic stack**: Curve25519 (key exchange), ChaCha20-Poly1305
  (symmetric encryption), BLAKE2s (hashing), SipHash24 (hashtable keys).
- **Full mesh vs hub-and-spoke**: full mesh gives optimal latency at the cost
  of O(n^2) configuration. Hub-and-spoke simplifies config but adds latency
  and creates a bottleneck. This tradeoff is why tools like Headscale/Tailscale
  exist -- they automate mesh configuration.

## Cleanup

```bash
make down
make clean    # also removes generated keys
```
