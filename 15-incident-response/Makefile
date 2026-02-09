# Lab 15: Incident Response & Break-Glass Drill
COMPOSE := docker compose

.PHONY: help up down test clean logs drill-1 drill-2 drill-3 drill-score break-glass-activate break-glass-deactivate reconstruct-timeline generate-postmortem

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-24s\033[0m %s\n", $$1, $$2}'

up: ## Start the full incident response environment
	$(COMPOSE) up -d --build
	@echo ""
	@echo "Waiting for services to be healthy..."
	@sleep 10
	@echo "Initializing Vault break-glass credentials..."
	@bash scripts/init-vault.sh
	@echo ""
	@echo "Environment ready!"
	@echo "  Auth Server: http://localhost:8080"
	@echo "  API Service: http://localhost:8081"
	@echo "  Vault UI:    http://localhost:8200 (token: ir-root-token)"
	@echo "  Grafana:     http://localhost:3000 (admin/admin)"
	@echo ""
	@echo "Run drills: make drill-1 | make drill-2 | make drill-3"

down: ## Tear down everything
	$(COMPOSE) down -v --remove-orphans

test: ## Run verification tests
	@bash verify.sh

clean: ## Full cleanup including images
	$(COMPOSE) down -v --remove-orphans --rmi local
	@rm -rf .drill-state/

logs: ## Show all service logs
	$(COMPOSE) logs -f --tail=50

drill-1: ## Drill 1: Compromised Service Account
	@bash scenarios/drill-1-compromised-account.sh

drill-2: ## Drill 2: Break-Glass Emergency Access
	@bash scenarios/drill-2-break-glass.sh

drill-3: ## Drill 3: Data Exfiltration Detection
	@bash scenarios/drill-3-exfiltration.sh

drill-score: ## Show scores from completed drills
	@bash scripts/drill-score.sh

break-glass-activate: ## Activate break-glass emergency access
	@bash scripts/break-glass.sh activate

break-glass-deactivate: ## Deactivate break-glass access
	@bash scripts/break-glass.sh deactivate

reconstruct-timeline: ## Reconstruct incident timeline from logs
	@bash scripts/reconstruct-timeline.sh

generate-postmortem: ## Generate post-mortem report template
	@bash scripts/generate-postmortem.sh
