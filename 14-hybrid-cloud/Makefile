# Lab 14: Hybrid Cloud Bridge

COMPOSE := docker compose -f docker-compose.yml

.PHONY: up down test clean logs show-network test-cross-site test-dns failover-test apply-acl

## ── Core targets ──────────────────────────────────────────

up:
	$(COMPOSE) up -d --build
	@echo "Waiting for Headscale to start..."
	@sleep 5
	@bash scripts/init-network.sh
	@echo "Waiting for nodes to register and routes to propagate..."
	@sleep 10
	@echo "Lab 14 is running. Use 'make show-network' to see status."

down:
	$(COMPOSE) down -v --remove-orphans

test:
	@bash verify.sh

clean: down
	@echo "Cleaned up all containers and volumes."

logs:
	$(COMPOSE) logs -f

## ── Diagnostics ───────────────────────────────────────────

show-network:
	@echo "=== Headscale Nodes ==="
	@docker exec headscale headscale nodes list 2>/dev/null || echo "Headscale not running"
	@echo ""
	@echo "=== On-Prem Client Status ==="
	@docker exec onprem-client tailscale status 2>/dev/null || echo "Not connected"
	@echo ""
	@echo "=== Cloud Client Status ==="
	@docker exec cloud-client tailscale status 2>/dev/null || echo "Not connected"

## ── Cross-site tests ──────────────────────────────────────

test-cross-site:
	@bash scripts/test-cross-site.sh

test-dns:
	@echo "=== Split DNS Test ==="
	@echo "Resolving cloud-app.cloud.internal from on-prem..."
	@docker exec onprem-client dig +short @10.100.0.53 cloud-app.cloud.internal 2>/dev/null || echo "DNS resolution failed"
	@echo ""
	@echo "Resolving onprem-app.onprem.internal from on-prem..."
	@docker exec onprem-client dig +short @10.100.0.53 onprem-app.onprem.internal 2>/dev/null || echo "DNS resolution failed"

failover-test:
	@bash scripts/failover-test.sh

apply-acl:
	@bash scripts/apply-acl.sh
