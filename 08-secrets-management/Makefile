# Lab 08: Dynamic Secrets with HashiCorp Vault
# ============================================
# Targets: up, down, test, clean, logs, vault-init, vault-unseal,
#          create-secret, get-dynamic-cred, encrypt-data

COMPOSE := docker compose
VAULT_ADDR := http://127.0.0.1:8200
VAULT_TOKEN := root-token

.PHONY: up down test clean logs vault-init vault-unseal create-secret get-dynamic-cred encrypt-data

## Start all containers and initialize Vault
up:
	$(COMPOSE) up -d --build
	@echo "Waiting for Vault to be ready..."
	@sleep 5
	@until curl -sf $(VAULT_ADDR)/v1/sys/health > /dev/null 2>&1; do \
		echo "  Vault not ready yet, waiting..."; sleep 2; \
	done
	@echo "Vault is ready at $(VAULT_ADDR)"
	@echo "Waiting for PostgreSQL to be ready..."
	@until docker exec vault-postgres pg_isready -U vault_admin -d appdb > /dev/null 2>&1; do \
		echo "  PostgreSQL not ready yet, waiting..."; sleep 2; \
	done
	@echo "PostgreSQL is ready"
	@echo ""
	@echo "Initializing Vault engines and policies..."
	@bash scripts/init-vault.sh
	@echo ""
	@echo "=== Lab 08 is running ==="
	@echo "Vault UI:    $(VAULT_ADDR)  (token: root-token)"
	@echo "Sample App:  http://127.0.0.1:5000"
	@echo "PostgreSQL:  127.0.0.1:5432 (vault_admin/vault_admin_password)"

## Stop and remove all containers and volumes
down:
	$(COMPOSE) down -v --remove-orphans

## Run automated verification
test:
	@bash verify.sh

## Alias for down plus remove generated artifacts
clean: down
	@rm -f /tmp/vault-app-token /tmp/vault-role-id /tmp/vault-secret-id
	@echo "Cleaned up all lab artifacts"

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Initialize Vault (engines, policies, roles) -- called by 'up'
vault-init:
	@bash scripts/init-vault.sh

## Unseal Vault (only needed if you sealed it during experiments)
vault-unseal:
	@echo "In dev mode, Vault is auto-unsealed. If you sealed it, restart:"
	@echo "  make down && make up"

## Store a static secret in KV v2
create-secret:
	@echo "Storing secret at secret/myapp/config..."
	@curl -sf --header "X-Vault-Token: $(VAULT_TOKEN)" \
		--request POST \
		--data '{"data": {"username": "admin", "password": "s3cret", "api_key": "abc-123-xyz"}}' \
		$(VAULT_ADDR)/v1/secret/data/myapp/config | jq .
	@echo ""
	@echo "Reading it back:"
	@curl -sf --header "X-Vault-Token: $(VAULT_TOKEN)" \
		$(VAULT_ADDR)/v1/secret/data/myapp/config | jq .data.data

## Generate dynamic database credentials
get-dynamic-cred:
	@echo "Requesting dynamic PostgreSQL credentials from Vault..."
	@curl -sf --header "X-Vault-Token: $(VAULT_TOKEN)" \
		$(VAULT_ADDR)/v1/database/creds/app-role | jq .
	@echo ""
	@echo "These credentials will auto-expire based on the configured TTL."

## Encrypt data using Transit secrets engine
encrypt-data:
	@echo "Encrypting 'hello world' with Transit engine..."
	@CIPHERTEXT=$$(curl -sf --header "X-Vault-Token: $(VAULT_TOKEN)" \
		--request POST \
		--data "{\"plaintext\": \"$$(echo -n 'hello world' | base64)\"}" \
		$(VAULT_ADDR)/v1/transit/encrypt/my-app-key | jq -r .data.ciphertext) && \
	echo "Ciphertext: $$CIPHERTEXT" && \
	echo "" && \
	echo "Decrypting..." && \
	curl -sf --header "X-Vault-Token: $(VAULT_TOKEN)" \
		--request POST \
		--data "{\"ciphertext\": \"$$CIPHERTEXT\"}" \
		$(VAULT_ADDR)/v1/transit/decrypt/my-app-key | jq -r '.data.plaintext | @base64d'
