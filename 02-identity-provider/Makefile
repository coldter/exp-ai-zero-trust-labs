# Lab 02: Identity Provider with Keycloak
# Targets: up, down, test, clean, logs, export-realm, import-realm

COMPOSE := docker compose
LAB_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

.PHONY: up down test clean logs export-realm import-realm

## Start all containers and wait for Keycloak readiness
up:
	@echo "==> Starting Lab 02: Identity Provider with Keycloak..."
	$(COMPOSE) up -d --build
	@echo "==> Waiting for Keycloak to be ready..."
	@timeout 120 bash -c 'until curl -sf http://localhost:8080/health/ready > /dev/null 2>&1; do sleep 2; echo "    Waiting for Keycloak..."; done' || \
		(echo "ERROR: Keycloak failed to start within 120 seconds"; exit 1)
	@echo "==> Keycloak is ready!"
	@echo ""
	@echo "  Keycloak Admin Console: http://localhost:8080  (admin/admin)"
	@echo "  Flask OIDC App:         http://localhost:5000"
	@echo "  oauth2-proxy:           http://localhost:4180"
	@echo "  httpbin (direct):       http://localhost:8888"
	@echo ""
	@echo "  Users: alice/alice (admin), bob/bob (developer), charlie/charlie (contractor)"

## Stop and remove all containers and volumes
down:
	@echo "==> Stopping Lab 02..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> Lab 02 stopped and cleaned up."

## Run automated verification
test:
	@echo "==> Running Lab 02 verification..."
	@bash $(LAB_DIR)verify.sh

## Full cleanup: down + remove generated artifacts
clean: down
	@echo "==> Removing generated artifacts..."
	@rm -rf $(LAB_DIR)app/__pycache__
	@docker image rm 02-identity-provider-flask-app 2>/dev/null || true
	@echo "==> Clean complete."

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Export the current realm configuration from Keycloak
export-realm:
	@echo "==> Exporting realm from Keycloak..."
	docker exec keycloak /opt/keycloak/bin/kc.sh export \
		--dir /tmp/export --realm zero-trust
	docker cp keycloak:/tmp/export/zero-trust-realm.json ./configs/realm-export.json
	@echo "==> Realm exported to configs/realm-export.json"

## Import realm configuration into Keycloak
import-realm:
	@echo "==> Importing realm into Keycloak..."
	docker cp ./configs/realm-export.json keycloak:/tmp/realm-export.json
	docker exec keycloak /opt/keycloak/bin/kc.sh import \
		--file /tmp/realm-export.json
	@echo "==> Realm imported. Restart Keycloak for changes to take effect."
