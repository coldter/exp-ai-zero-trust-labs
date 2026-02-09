.PHONY: prereq-check list clean-all network-up network-down help

SHELL := /bin/bash
COURSE_DIR := $(shell dirname $(realpath $(lastword $(MAKEFILE_LIST))))
LABS := 01-certificate-authority \
        02-identity-provider \
        03-wireguard-fundamentals \
        04-overlay-network \
        05-zero-trust-ssh \
        06-workload-identity \
        07-identity-aware-proxy \
        08-secrets-management \
        09-policy-as-code \
        10-scim-lifecycle \
        11-microsegmentation \
        12-observability \
        13-attack-simulation \
        14-hybrid-cloud \
        15-incident-response

help: ## Show this help message
	@echo "Zero Trust Course - Root Makefile"
	@echo ""
	@echo "Targets:"
	@echo "  prereq-check   Verify all required tools are installed"
	@echo "  list           List all labs"
	@echo "  clean-all      Tear down all running labs"
	@echo "  network-up     Create the shared Docker network"
	@echo "  network-down   Remove the shared Docker network"
	@echo ""
	@echo "Per-lab targets (example for lab 01):"
	@echo "  lab-01-up      Start lab 01"
	@echo "  lab-01-down    Stop lab 01"
	@echo "  lab-01-test    Test lab 01"
	@echo "  lab-01-logs    Tail lab 01 logs"
	@echo ""
	@echo "Labs:"
	@for lab in $(LABS); do echo "  $$lab"; done

prereq-check: ## Check that all prerequisites are installed
	@bash $(COURSE_DIR)/shared/scripts/prereq-check.sh

list: ## List all available labs
	@echo "Available labs:"
	@echo ""
	@for lab in $(LABS); do \
		num=$$(echo $$lab | cut -d- -f1); \
		name=$$(echo $$lab | cut -d- -f2-); \
		printf "  %s  %s\n" "$$num" "$$name"; \
	done

clean-all: ## Tear down all running labs and remove shared network
	@bash $(COURSE_DIR)/shared/scripts/cleanup-all.sh

network-up: ## Create the shared Docker network
	@docker compose -f $(COURSE_DIR)/shared/docker/base-network.yml up -d 2>/dev/null || \
		docker network create --subnet=172.30.0.0/16 zero-trust-lab-net 2>/dev/null || \
		echo "Network zero-trust-lab-net already exists"

network-down: ## Remove the shared Docker network
	@docker network rm zero-trust-lab-net 2>/dev/null || echo "Network not found"

# Generate per-lab convenience targets.
# Usage: make lab-01-up, make lab-01-down, make lab-01-test, make lab-01-logs
define LAB_TARGETS
.PHONY: lab-$(1)-up lab-$(1)-down lab-$(1)-test lab-$(1)-logs

lab-$(1)-up:
	@$(MAKE) -C $(COURSE_DIR)/$(2) up

lab-$(1)-down:
	@$(MAKE) -C $(COURSE_DIR)/$(2) down

lab-$(1)-test:
	@$(MAKE) -C $(COURSE_DIR)/$(2) test

lab-$(1)-logs:
	@$(MAKE) -C $(COURSE_DIR)/$(2) logs
endef

$(foreach lab,$(LABS),$(eval $(call LAB_TARGETS,$(shell echo $(lab) | cut -d- -f1),$(lab))))
