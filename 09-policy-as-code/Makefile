# Lab 09: Policy-as-Code with Open Policy Agent
# ===============================================
# Targets: up, down, test, clean, logs, test-policy, eval-policy, build-bundle

COMPOSE := docker compose

.PHONY: up down test clean logs test-policy eval-policy build-bundle

## Build the policy bundle, then start all containers
up: build-bundle
	$(COMPOSE) up -d --build
	@echo "Waiting for OPA to be ready..."
	@sleep 3
	@until curl -sf http://127.0.0.1:8181/health > /dev/null 2>&1; do \
		echo "  OPA not ready yet, waiting..."; sleep 2; \
	done
	@echo ""
	@echo "=== Lab 09 is running ==="
	@echo "OPA Server:     http://127.0.0.1:8181"
	@echo "Sample API:     http://127.0.0.1:8080"
	@echo "Bundle Server:  http://127.0.0.1:8888"

## Stop and remove all containers
down:
	$(COMPOSE) down -v --remove-orphans

## Run automated verification
test:
	@bash verify.sh

## Stop containers and remove generated artifacts
clean: down
	@rm -rf bundles/bundle.tar.gz
	@echo "Cleaned up all lab artifacts"

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Run Rego unit tests locally (requires opa binary or uses Docker)
test-policy:
	@echo "=== Running Rego policy tests ==="
	@docker run --rm -v $(PWD)/policies:/policies \
		openpolicyagent/opa:0.60.0 test /policies -v

## Evaluate a sample policy query
eval-policy:
	@echo "=== Evaluating RBAC policy ==="
	@echo "Query: Can admin read documents?"
	@docker run --rm -v $(PWD)/policies:/policies \
		openpolicyagent/opa:0.60.0 eval \
		-d /policies \
		-i /dev/stdin \
		'data.authz.allow' \
		<<< '{"user": "alice", "role": "admin", "action": "read", "resource": "documents"}' | jq .
	@echo ""
	@echo "Query: Can viewer delete documents?"
	@docker run --rm -v $(PWD)/policies:/policies \
		openpolicyagent/opa:0.60.0 eval \
		-d /policies \
		-i /dev/stdin \
		'data.authz.allow' \
		<<< '{"user": "bob", "role": "viewer", "action": "delete", "resource": "documents"}' | jq .

## Build a policy bundle (tar.gz) for the bundle server
build-bundle:
	@echo "Building policy bundle..."
	@mkdir -p bundles
	@tar czf bundles/bundle.tar.gz -C policies .
	@echo "Bundle built: bundles/bundle.tar.gz"
