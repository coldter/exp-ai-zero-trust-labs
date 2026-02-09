# Lab 10: SCIM Provisioning Pipeline
# Targets: up, down, test, clean, logs, create-user, delete-user, sync, show-users

COMPOSE := docker compose
LAB_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

.PHONY: up down test clean logs create-user delete-user sync show-users

## Start Keycloak, SCIM bridge, and target app
up:
	@echo "==> Starting Lab 10: SCIM Provisioning Pipeline..."
	$(COMPOSE) up -d --build
	@echo "==> Waiting for Keycloak to be ready..."
	@timeout 120 bash -c 'until curl -sf http://localhost:8080/health/ready > /dev/null 2>&1; do sleep 2; echo "    Waiting for Keycloak..."; done' || \
		(echo "ERROR: Keycloak failed to start"; exit 1)
	@echo "==> Keycloak is ready!"
	@echo "==> Waiting for SCIM target app..."
	@timeout 30 bash -c 'until curl -sf http://localhost:8001/health > /dev/null 2>&1; do sleep 1; echo "    Waiting for target app..."; done' || \
		(echo "ERROR: Target app failed to start"; exit 1)
	@echo "==> Target app is ready!"
	@echo "==> Waiting for initial sync (15 seconds)..."
	@sleep 15
	@echo "==> Triggering initial sync..."
	@curl -sf -X POST http://localhost:8000/api/sync > /dev/null 2>&1 || true
	@echo ""
	@echo "  Keycloak Admin:    http://localhost:8080  (admin/admin)"
	@echo "  SCIM Bridge:       http://localhost:8000/api/status"
	@echo "  Target App (SCIM): http://localhost:8001/scim/v2/Users"
	@echo ""
	@echo "  Users: alice (admin), bob (developer), charlie (contractor)"

## Stop and remove all containers and volumes
down:
	@echo "==> Stopping Lab 10..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> Lab 10 stopped and cleaned up."

## Run automated verification
test:
	@echo "==> Running Lab 10 verification..."
	@bash $(LAB_DIR)verify.sh

## Full cleanup
clean: down
	@echo "==> Removing generated artifacts..."
	@docker image rm 10-scim-lifecycle-scim-bridge 10-scim-lifecycle-scim-target-app 2>/dev/null || true
	@echo "==> Clean complete."

## Tail logs
logs:
	$(COMPOSE) logs -f

## Create a user in Keycloak
## Usage: make create-user USER=dave EMAIL=dave@example.com GROUP=developer
create-user:
	@bash $(LAB_DIR)scripts/create-user-in-idp.sh \
		$(or $(USER),newuser) \
		$(or $(EMAIL),newuser@zero-trust.lab) \
		$(or $(GROUP),developer)

## Delete a user from Keycloak
## Usage: make delete-user USER=dave
delete-user:
	@bash $(LAB_DIR)scripts/disable-user-in-idp.sh $(or $(USER),newuser)

## Trigger a sync
sync:
	@echo "==> Triggering SCIM sync..."
	@curl -s -X POST http://localhost:8000/api/sync | jq .

## Show users in both Keycloak and target app
show-users:
	@bash $(LAB_DIR)scripts/show-users.sh
