# Lab 13: Credential Compromise Simulation
# ==========================================
# Targets: up, down, test, clean, logs, scenario-1-token-theft,
#          scenario-2-lateral-movement, scenario-3-session-hijack,
#          measure-blast-radius, reconstruct-timeline

COMPOSE := docker compose
LAB_NAME := lab-13-attack-simulation

.PHONY: up down test clean logs \
        scenario-1-token-theft scenario-2-lateral-movement scenario-3-session-hijack \
        measure-blast-radius reconstruct-timeline

## up: Start the target environment and attacker container
up:
	@echo "==> Starting $(LAB_NAME)..."
	@echo ""
	@echo "    EDUCATIONAL LAB: All attacks target your own local containers."
	@echo ""
	$(COMPOSE) up -d --build
	@echo "==> Waiting for services..."
	@sleep 3
	@for svc in auth-server api-server database; do \
		printf "    Waiting for %-20s" "$$svc..."; \
		timeout=60; \
		while [ $$timeout -gt 0 ]; do \
			status=$$(docker inspect --format='{{.State.Health.Status}}' zt-$$svc 2>/dev/null); \
			if [ "$$status" = "healthy" ]; then \
				echo "ready"; \
				break; \
			fi; \
			sleep 2; \
			timeout=$$((timeout - 2)); \
		done; \
		if [ $$timeout -le 0 ]; then \
			echo "TIMEOUT"; \
		fi; \
	done
	@echo "==> Installing tools in attacker container..."
	@docker exec zt-attacker apk add --no-cache bash curl jq nmap-ncat > /dev/null 2>&1
	@echo ""
	@echo "==> Lab environment ready!"
	@echo "    Auth Server: http://localhost:8081"
	@echo "    API Server:  http://localhost:8082"
	@echo ""
	@echo "    Run attack scenarios:"
	@echo "      make scenario-1-token-theft"
	@echo "      make scenario-2-lateral-movement"
	@echo "      make scenario-3-session-hijack"

## down: Stop and remove all containers, volumes, and networks
down:
	@echo "==> Stopping $(LAB_NAME)..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> All resources removed."

## test: Run the automated verification script
test:
	@echo "==> Running verification tests..."
	@bash verify.sh

## clean: Full cleanup
clean: down
	@echo "==> Clean complete."

## logs: Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## scenario-1-token-theft: Run the token theft and replay attack
scenario-1-token-theft:
	@echo "==> Running Scenario 1: Token Theft & Replay..."
	@docker exec zt-attacker bash /attack/scenarios/scenario-1-token-theft.sh

## scenario-2-lateral-movement: Run the lateral movement attack
scenario-2-lateral-movement:
	@echo "==> Running Scenario 2: Lateral Movement..."
	@docker exec zt-attacker bash /attack/scenarios/scenario-2-lateral-movement.sh

## scenario-3-session-hijack: Run the credential stuffing attack
scenario-3-session-hijack:
	@echo "==> Running Scenario 3: Credential Stuffing..."
	@docker exec zt-attacker bash /attack/scenarios/scenario-3-credential-stuffing.sh

## measure-blast-radius: Measure the blast radius of compromised credentials
measure-blast-radius:
	@echo "==> Measuring blast radius..."
	@bash scripts/measure-blast-radius.sh

## reconstruct-timeline: Build attack timeline from logs
reconstruct-timeline:
	@echo "==> Reconstructing attack timeline..."
	@bash scripts/reconstruct-timeline.sh
