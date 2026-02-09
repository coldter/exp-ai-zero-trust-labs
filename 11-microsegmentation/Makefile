# Lab 11: Microsegmentation & Blast Radius
# ==========================================
# Targets: up-flat, up-segmented, down, test, clean, logs,
#          attack-flat, attack-segmented, show-blast-radius

COMPOSE := docker compose

.PHONY: up up-flat up-segmented down test clean logs attack-flat attack-segmented show-blast-radius

## Start the segmented (secure) version (default)
up: up-segmented

## Start the flat (insecure) network version
up-flat:
	$(COMPOSE) -f docker-compose.flat.yml up -d
	@echo "Installing network tools in attacker container..."
	@docker exec seg-attacker sh -c "apk add --no-cache curl nmap-ncat bind-tools > /dev/null 2>&1" || true
	@echo ""
	@echo "=== Flat Network Mode (INSECURE) ==="
	@echo "All services are on the same network."
	@echo "Run 'make attack-flat' to see lateral movement."

## Start the segmented (secure) network version
up-segmented:
	$(COMPOSE) -f docker-compose.segmented.yml up -d
	@echo "Installing network tools in attacker container..."
	@docker exec seg-attacker sh -c "apk add --no-cache curl nmap-ncat bind-tools > /dev/null 2>&1" || true
	@echo ""
	@echo "=== Segmented Network Mode (SECURE) ==="
	@echo "Services are isolated on separate networks."
	@echo "Run 'make attack-segmented' to see containment."

## Stop and remove all containers and networks
down:
	-$(COMPOSE) -f docker-compose.flat.yml down -v --remove-orphans 2>/dev/null
	-$(COMPOSE) -f docker-compose.segmented.yml down -v --remove-orphans 2>/dev/null

## Run automated verification
test:
	@bash verify.sh

## Alias for down plus cleanup
clean: down
	@echo "Cleaned up all lab artifacts"

## Tail logs from all containers
logs:
	-$(COMPOSE) -f docker-compose.flat.yml logs -f 2>/dev/null || \
	$(COMPOSE) -f docker-compose.segmented.yml logs -f

## Run lateral movement attack on flat network
attack-flat:
	@bash scripts/lateral-movement.sh flat

## Run lateral movement attack on segmented network
attack-segmented:
	@bash scripts/lateral-movement.sh segmented

## Show blast radius comparison
show-blast-radius:
	@bash scripts/blast-radius-report.sh
