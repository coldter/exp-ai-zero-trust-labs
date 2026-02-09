# Lab 07: Identity-Aware Proxy with Pomerium
# =============================================
# Targets: up, down, test, clean, logs, show-routes, test-access

COMPOSE := docker compose -f docker-compose.yml
LAB     := 07-identity-aware-proxy

.PHONY: up down test clean logs show-routes test-access

## Start the lab environment
up:
	@echo "==> Starting Lab 07: Identity-Aware Proxy..."
	$(COMPOSE) up -d --build
	@echo ""
	@echo "==> Waiting for services to be ready..."
	@echo "    (Keycloak takes ~30s to start)"
	@sleep 10
	@echo ""
	@echo "==> Lab 07 is running!"
	@echo ""
	@echo "    Keycloak  : http://localhost:8080  (admin/admin)"
	@echo "    Pomerium  : https://localhost:443"
	@echo ""
	@echo "    Add to /etc/hosts:"
	@echo "      127.0.0.1 authenticate.localhost.pomerium.io"
	@echo "      127.0.0.1 public.localhost.pomerium.io"
	@echo "      127.0.0.1 internal.localhost.pomerium.io"
	@echo "      127.0.0.1 admin.localhost.pomerium.io"
	@echo ""
	@echo "    Then visit in your browser:"
	@echo "      https://public.localhost.pomerium.io     (any user)"
	@echo "      https://internal.localhost.pomerium.io   (alice, bob)"
	@echo "      https://admin.localhost.pomerium.io      (alice only)"
	@echo ""
	@echo "    Users: alice/alice123 (admin), bob/bob123 (dev), charlie/charlie123 (viewer)"
	@echo ""
	@echo "Run 'make test' to verify everything works."

## Stop and remove all containers and volumes
down:
	@echo "==> Tearing down Lab 07..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> Done."

## Run automated verification tests
test:
	@echo "==> Running Lab 07 verification tests..."
	@bash verify.sh

## Full cleanup
clean: down
	@echo "==> Clean complete."

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Show Pomerium routes
show-routes:
	@echo "==> Pomerium Routes:"
	@echo "    public.localhost.pomerium.io   -> public-app:3000   (any authenticated user)"
	@echo "    internal.localhost.pomerium.io -> internal-app:3000 (admin, developer groups)"
	@echo "    admin.localhost.pomerium.io    -> admin-app:3000    (admin group only)"

## Run access control test script
test-access:
	@bash scripts/test-access.sh
