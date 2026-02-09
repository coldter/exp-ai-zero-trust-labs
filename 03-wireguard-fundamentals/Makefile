# Lab 03: WireGuard Mesh Network
# Default topology: full-mesh

COMPOSE := docker compose -f docker-compose.yml
TOPOLOGY ?= full-mesh

.PHONY: up down test clean logs gen-keys show-mesh topology-full topology-hub-spoke topology-p2p

## ── Core targets ──────────────────────────────────────────

up: gen-keys _ensure-active
	$(COMPOSE) up -d --build
	@echo "Waiting for WireGuard interfaces to come up..."
	@sleep 5
	@echo "Lab 03 is running (topology: $$(cat configs/.active-topology 2>/dev/null || echo 'full-mesh'))"

down:
	$(COMPOSE) down -v --remove-orphans

test: up
	@bash verify.sh

clean: down
	rm -rf configs/keys configs/active configs/.active-topology
	@echo "Cleaned generated keys and active topology."

logs:
	$(COMPOSE) logs -f

## ── Key management ────────────────────────────────────────

gen-keys:
	@bash scripts/gen-keys.sh

## ── Topology switching ────────────────────────────────────

topology-full:
	@echo "full-mesh" > configs/.active-topology
	@bash scripts/activate-topology.sh full-mesh
	@echo "Topology set to full-mesh."

topology-hub-spoke:
	@echo "hub-spoke" > configs/.active-topology
	@bash scripts/activate-topology.sh hub-spoke
	@echo "Topology set to hub-and-spoke."

topology-p2p:
	@echo "point-to-point" > configs/.active-topology
	@bash scripts/activate-topology.sh point-to-point
	@echo "Topology set to point-to-point."

## ── Diagnostics ───────────────────────────────────────────

show-mesh:
	@echo "=== WireGuard status on all peers ==="
	@for peer in peer-a peer-b peer-c hub; do \
		echo "--- $$peer ---"; \
		docker exec $$peer wg show 2>/dev/null || echo "(not running)"; \
		echo; \
	done

## ── Internal helpers ──────────────────────────────────────

_ensure-active:
	@if [ ! -d configs/active ]; then \
		echo "No active topology set. Defaulting to full-mesh."; \
		bash scripts/activate-topology.sh full-mesh; \
		echo "full-mesh" > configs/.active-topology; \
	fi
