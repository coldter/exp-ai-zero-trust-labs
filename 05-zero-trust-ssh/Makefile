# Lab 05: Zero-Trust SSH with Certificates
# Targets: up, down, test, clean, logs, issue-user-cert, issue-host-cert, ssh-connect, show-cert

COMPOSE := docker compose
LAB_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

.PHONY: up down test clean logs issue-user-cert issue-host-cert ssh-connect show-cert

## Start SSH CA, servers, and client containers
up:
	@echo "==> Starting Lab 05: Zero-Trust SSH with Certificates..."
	$(COMPOSE) up -d --build
	@echo "==> Waiting for SSH CA (step-ca) to be ready..."
	@timeout 60 bash -c 'until docker exec ssh-ca step ca health --ca-url https://localhost:9443 --root /home/step/certs/root_ca.crt 2>/dev/null | grep -q "ok"; do sleep 2; echo "    Waiting for step-ca..."; done' || \
		(echo "ERROR: step-ca failed to start"; exit 1)
	@echo "==> SSH CA is ready!"
	@echo ""
	@echo "==> Issuing initial user certificates..."
	@docker exec ssh-client bash /scripts/issue-user-cert.sh alice admin,developer 1h 2>/dev/null || echo "    (will retry during test)"
	@docker exec ssh-client bash /scripts/issue-user-cert.sh bob developer 1h 2>/dev/null || echo "    (will retry during test)"
	@echo ""
	@echo "  SSH CA (step-ca):  https://localhost:9000"
	@echo "  SSH Server 1:      ssh -p 2201 alice@localhost"
	@echo "  SSH Server 2:      ssh -p 2202 alice@localhost"
	@echo ""
	@echo "  Issue certs:  docker exec ssh-client bash /scripts/issue-user-cert.sh <user> <principals> <ttl>"
	@echo "  SSH connect:  docker exec ssh-client ssh -i /certs/alice alice@ssh-server-1"

## Stop and remove all containers and volumes
down:
	@echo "==> Stopping Lab 05..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> Lab 05 stopped and cleaned up."

## Run automated verification
test:
	@echo "==> Running Lab 05 verification..."
	@bash $(LAB_DIR)verify.sh

## Full cleanup
clean: down
	@echo "==> Removing generated artifacts..."
	@docker image rm 05-zero-trust-ssh-ssh-server-1 05-zero-trust-ssh-ssh-server-2 05-zero-trust-ssh-ssh-client 2>/dev/null || true
	@echo "==> Clean complete."

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Issue a user certificate (interactive)
## Usage: make issue-user-cert USER=alice PRINCIPALS=admin,developer TTL=5m
issue-user-cert:
	@docker exec ssh-client bash /scripts/issue-user-cert.sh \
		$(or $(USER),alice) \
		$(or $(PRINCIPALS),admin) \
		$(or $(TTL),5m) \
		$(FORCE_CMD)

## Issue a host certificate (interactive)
## Usage: make issue-host-cert HOST=ssh-server-1 PRINCIPAL=web-prod
issue-host-cert:
	@docker exec ssh-client bash /scripts/issue-host-cert.sh \
		$(or $(HOST),ssh-server-1) \
		$(or $(PRINCIPAL),web-prod)

## SSH into a server using certificates
## Usage: make ssh-connect USER=alice SERVER=ssh-server-1
ssh-connect:
	@docker exec -it ssh-client ssh -i /certs/$(or $(USER),alice) \
		$(or $(USER),alice)@$(or $(SERVER),ssh-server-1)

## Show certificate details
## Usage: make show-cert USER=alice
show-cert:
	@docker exec ssh-client bash /scripts/show-cert.sh $(or $(USER),alice)
