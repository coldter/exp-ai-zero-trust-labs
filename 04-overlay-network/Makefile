# Lab 04: Overlay Network with Headscale & ACLs

COMPOSE := docker compose -f docker-compose.yml
POLICY ?= allow-all

.PHONY: up down test clean logs register-nodes show-status apply-acl test-acl

## ── Core targets ──────────────────────────────────────────

up:
	$(COMPOSE) up -d --build
	@echo "Waiting for Headscale to start..."
	@sleep 5
	@bash scripts/init-headscale.sh
	@echo "Waiting for nodes to register..."
	@sleep 10
	@bash scripts/register-nodes.sh
	@echo "Lab 04 is running. Use 'make show-status' to see node list."

down:
	$(COMPOSE) down -v --remove-orphans

test: up
	@bash verify.sh

clean: down
	@echo "Cleaned up all containers and volumes."

logs:
	$(COMPOSE) logs -f

## ── Node management ───────────────────────────────────────

register-nodes:
	@bash scripts/register-nodes.sh

show-status:
	@docker exec headscale headscale nodes list 2>/dev/null || echo "Headscale is not running."

## ── ACL management ────────────────────────────────────────

apply-acl:
	@bash scripts/apply-acl.sh $(POLICY)

test-acl:
	@bash scripts/test-connectivity.sh
