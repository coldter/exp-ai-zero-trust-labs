# Lab 06: Workload Identity with SPIFFE/SPIRE
# ==============================================
# Targets: up, down, test, clean, logs, register-workloads, show-svids, rotate

COMPOSE := docker compose -f docker-compose.yml
LAB     := 06-workload-identity

.PHONY: up down test clean logs register-workloads show-svids rotate

## Start the lab environment
up:
	@echo "==> Starting Lab 06: Workload Identity with SPIFFE/SPIRE..."
	$(COMPOSE) up -d --build
	@echo ""
	@echo "==> Waiting for SPIRE server to be healthy..."
	@sleep 5
	@$(COMPOSE) exec -T spire-server /opt/spire/bin/spire-server healthcheck 2>/dev/null && \
		echo "    SPIRE server: healthy" || echo "    SPIRE server: starting..."
	@echo ""
	@echo "==> Lab 06 is running!"
	@echo "    SPIRE Server : localhost:8081"
	@echo "    Frontend     : http://localhost:8080"
	@echo "    Backend      : https://localhost:8443"
	@echo ""
	@echo "Run 'make test' to verify everything works."

## Stop and remove all containers and volumes
down:
	@echo "==> Tearing down Lab 06..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> Done."

## Run automated verification tests
test:
	@echo "==> Running Lab 06 verification tests..."
	@bash verify.sh

## Full cleanup
clean: down
	@echo "==> Clean complete."

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Register workloads manually (already done at startup)
register-workloads:
	@echo "==> Registering workloads with SPIRE..."
	$(COMPOSE) exec spire-server /opt/spire/bin/spire-server entry show

## Show current SVIDs and registration entries
show-svids:
	@echo "==> SPIRE Registration Entries:"
	$(COMPOSE) exec spire-server /opt/spire/bin/spire-server entry show
	@echo ""
	@echo "==> Attested Agents:"
	$(COMPOSE) exec spire-server /opt/spire/bin/spire-server agent list

## Force SVID rotation by restarting workloads
rotate:
	@echo "==> Forcing SVID rotation by restarting workloads..."
	$(COMPOSE) restart frontend backend
	@echo "==> Workloads restarted. New SVIDs will be issued."
