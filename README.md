# Zero Trust Networking: Hands-On Course

> ⚠️ **AI-generated practice labs.** These materials help you learn zero-trust concepts through hands-on exercises. Please review all scripts and configurations before running them — run at your own risk.

A practical, vendor-neutral course that teaches zero-trust networking principles
through 15 self-contained labs. Every lab runs locally using Docker and
open-source tools -- no cloud accounts required.

## What You Will Learn

- Build and operate a private Certificate Authority (step-ca)
- Deploy an identity provider (Keycloak) with OIDC/SAML
- Create encrypted overlay networks with WireGuard and Headscale
- Implement zero-trust SSH access with short-lived certificates
- Issue and verify workload identity using SPIFFE/SPIRE
- Run an identity-aware proxy for application-layer access control
- Manage secrets with HashiCorp Vault
- Write and enforce policy-as-code with Open Policy Agent
- Automate identity lifecycle with SCIM provisioning
- Apply microsegmentation to container workloads
- Collect and correlate zero-trust telemetry
- Simulate real attacks against your zero-trust environment
- Extend zero-trust patterns to hybrid-cloud topologies
- Practice incident response in a zero-trust architecture

## Prerequisites

| Tool | Required | Install |
|------|----------|---------|
| Docker | Yes | https://docs.docker.com/get-docker/ |
| Docker Compose v2 | Yes | Ships with Docker Desktop; otherwise `apt install docker-compose-plugin` |
| WireGuard tools | Yes | `apt install wireguard-tools` / `brew install wireguard-tools` |
| OpenSSL | Yes | Usually pre-installed; `apt install openssl` |
| curl | Yes | Usually pre-installed; `apt install curl` |
| jq | Yes | `apt install jq` / `brew install jq` |
| k3d | Optional | https://k3d.io -- needed for labs 06, 09, 11 |
| step CLI | Optional | https://smallstep.com/docs/step-cli/installation/ |

Run the prerequisite check:

```bash
make prereq-check
```

## Quick Start

```bash
# Check prerequisites
make prereq-check

# List all labs
make list

# Run a single lab
cd 01-certificate-authority
make up        # Start the lab environment
make test      # Run automated verification
make down      # Tear everything down

# Tear down ALL labs at once
make clean-all
```

## Lab Index

| # | Lab | Description |
|---|-----|-------------|
| 01 | [certificate-authority](01-certificate-authority/) | Build a private CA with step-ca and issue short-lived TLS certificates |
| 02 | [identity-provider](02-identity-provider/) | Deploy Keycloak as an OIDC/SAML identity provider |
| 03 | [wireguard-fundamentals](03-wireguard-fundamentals/) | Create point-to-point WireGuard tunnels and understand the cryptokey routing table |
| 04 | [overlay-network](04-overlay-network/) | Build a multi-node overlay network with Headscale and Tailscale clients |
| 05 | [zero-trust-ssh](05-zero-trust-ssh/) | Replace SSH keys with short-lived certificates issued by your CA |
| 06 | [workload-identity](06-workload-identity/) | Deploy SPIFFE/SPIRE to assign cryptographic identities to workloads |
| 07 | [identity-aware-proxy](07-identity-aware-proxy/) | Put applications behind an identity-aware proxy (Pomerium/OAuth2 Proxy) |
| 08 | [secrets-management](08-secrets-management/) | Store and rotate secrets with HashiCorp Vault and dynamic credentials |
| 09 | [policy-as-code](09-policy-as-code/) | Write and enforce access policies with Open Policy Agent |
| 10 | [scim-lifecycle](10-scim-lifecycle/) | Automate user provisioning and deprovisioning with SCIM |
| 11 | [microsegmentation](11-microsegmentation/) | Apply network policies and microsegmentation to container workloads |
| 12 | [observability](12-observability/) | Collect, correlate, and visualize zero-trust telemetry |
| 13 | [attack-simulation](13-attack-simulation/) | Simulate lateral movement and credential theft against your zero-trust setup |
| 14 | [hybrid-cloud](14-hybrid-cloud/) | Extend zero-trust patterns across simulated on-prem and cloud environments |
| 15 | [incident-response](15-incident-response/) | Practice detection, containment, and recovery in a zero-trust architecture |

## Lab Conventions

Every lab follows a consistent structure so you always know what to expect.

### Directory Layout

```
course/<lab-name>/
  README.md              # Full lab guide
  docker-compose.yml     # All infrastructure for this lab
  Makefile               # Standard targets: up, down, test, clean, logs
  verify.sh              # Automated test script
  config/                # Configuration files (optional)
  scripts/               # Helper scripts (optional)
```

### Makefile Targets

Every lab Makefile **must** provide these targets:

| Target | Purpose |
|--------|---------|
| `up` | Start all containers and wait for readiness |
| `down` | Stop and remove all containers and volumes |
| `test` | Run `verify.sh` to check the lab works |
| `clean` | Alias for `down` plus remove generated artifacts |
| `logs` | Tail logs from all containers |

### README Format

Each lab README follows this outline:

1. **Title** -- lab number and name
2. **What You Will Learn** -- bullet list of learning objectives
3. **Prerequisites** -- prior labs or tools needed
4. **Architecture** -- ASCII diagram of the lab topology
5. **Quick Start** -- `make up && make test && make down`
6. **Step-by-Step Guide** -- detailed walkthrough
7. **Experiments** -- things to try, break, or extend
8. **Key Takeaways** -- summary of concepts demonstrated
9. **Cleanup** -- `make down`

### Design Principles

- **Self-contained**: every lab brings up and tears down its own infrastructure.
- **Destroyable**: `make down` must remove everything. No leftover state.
- **Vendor-neutral**: use open-source tools only (Keycloak not Okta, Headscale
  not Tailscale managed, step-ca not a commercial CA, etc.).
- **No cloud accounts**: everything runs locally in Docker unless the lab
  explicitly states otherwise.
- **Shared network**: labs may attach containers to the shared Docker network
  defined in `shared/docker/base-network.yml` when cross-lab communication
  is needed.

## Repository Structure

```
course/
  README.md                     # This file
  Makefile                      # Root Makefile (prereq-check, list, clean-all)
  shared/
    scripts/
      prereq-check.sh           # Prerequisite verification script
      cleanup-all.sh            # Tear down all labs
    docker/
      base-network.yml          # Shared Docker network definition
  01-certificate-authority/
  02-identity-provider/
  03-wireguard-fundamentals/
  ...
  15-incident-response/
```
