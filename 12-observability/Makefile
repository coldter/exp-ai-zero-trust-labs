# Lab 12: Observability Stack for Zero-Trust
# ============================================
# Targets: up, down, test, clean, logs, generate-traffic, trigger-alert, show-dashboards

COMPOSE := docker compose
LAB_NAME := lab-12-observability

.PHONY: up down test clean logs generate-traffic trigger-alert show-dashboards

## up: Start the full observability stack (Grafana, Loki, Prometheus, Alertmanager, event generator)
up:
	@echo "==> Starting $(LAB_NAME)..."
	$(COMPOSE) up -d --build
	@echo "==> Waiting for services to become healthy..."
	@sleep 5
	@for svc in loki prometheus alertmanager grafana event-generator; do \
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
			echo "TIMEOUT (may still be starting)"; \
		fi; \
	done
	@echo ""
	@echo "==> Observability stack is running!"
	@echo "    Grafana:      http://localhost:3000  (admin/admin)"
	@echo "    Prometheus:   http://localhost:9090"
	@echo "    Alertmanager: http://localhost:9093"
	@echo "    Loki:         http://localhost:3100"
	@echo ""

## down: Stop and remove all containers, volumes, and networks
down:
	@echo "==> Stopping $(LAB_NAME)..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> All resources removed."

## test: Run the automated verification script
test:
	@echo "==> Running verification tests..."
	@bash verify.sh

## clean: Full cleanup (down + remove generated artifacts)
clean: down
	@echo "==> Cleaning generated artifacts..."
	@rm -f app/events.log
	@echo "==> Clean complete."

## logs: Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## generate-traffic: Generate normal auth/access traffic for 30 seconds
generate-traffic:
	@echo "==> Generating normal traffic for 30 seconds..."
	@bash scripts/generate-normal-traffic.sh
	@echo "==> Done. Check Grafana dashboards at http://localhost:3000"

## trigger-alert: Generate attack traffic to trigger alerts
trigger-alert:
	@echo "==> Generating attack traffic (brute force, impossible travel, privilege escalation)..."
	@bash scripts/generate-attack-traffic.sh
	@echo ""
	@echo "==> Attack traffic generated. Check:"
	@echo "    Alertmanager: http://localhost:9093"
	@echo "    Grafana:      http://localhost:3000 (Security Alerts dashboard)"

## show-dashboards: Print dashboard URLs
show-dashboards:
	@echo "Grafana Dashboards:"
	@echo "  Auth Overview:    http://localhost:3000/d/auth-overview/auth-overview"
	@echo "  Access Patterns:  http://localhost:3000/d/access-patterns/access-patterns"
	@echo "  Security Alerts:  http://localhost:3000/d/security-alerts/security-alerts"
