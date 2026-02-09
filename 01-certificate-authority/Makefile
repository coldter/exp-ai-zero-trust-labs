# Lab 01: Certificate Authority
# ================================
# Targets: up, down, test, clean, logs, issue-cert, revoke-cert

COMPOSE := docker compose -f docker-compose.yml
LAB     := 01-certificate-authority

.PHONY: up down test clean logs issue-cert revoke-cert

## Start the lab environment (CA + mTLS demo)
up:
	@echo "==> Starting Lab 01: Certificate Authority..."
	$(COMPOSE) up -d --build
	@echo ""
	@echo "==> Waiting for all services to be healthy..."
	@$(COMPOSE) exec -T step-ca step ca health \
		--ca-url https://localhost:9000 \
		--root /home/step/certs/root_ca.crt 2>/dev/null && \
		echo "    step-ca: healthy" || echo "    step-ca: waiting..."
	@echo ""
	@echo "==> Lab 01 is running!"
	@echo "    CA dashboard : https://localhost:9000"
	@echo "    mTLS server  : https://localhost:8443"
	@echo "    Client proxy : http://localhost:8080"
	@echo ""
	@echo "Run 'make test' to verify everything works."

## Stop and remove all containers and volumes
down:
	@echo "==> Tearing down Lab 01..."
	$(COMPOSE) down -v --remove-orphans
	@echo "==> Done."

## Run automated verification tests
test:
	@echo "==> Running Lab 01 verification tests..."
	@bash verify.sh

## Full cleanup: down + remove any generated artifacts
clean: down
	@echo "==> Removing generated artifacts..."
	rm -rf ./generated-certs
	@echo "==> Clean complete."

## Tail logs from all containers
logs:
	$(COMPOSE) logs -f

## Issue a new certificate (example: make issue-cert SAN=myservice)
issue-cert:
	@if [ -z "$(SAN)" ]; then \
		echo "Usage: make issue-cert SAN=<hostname>"; \
		echo "Example: make issue-cert SAN=myservice.local"; \
		exit 1; \
	fi
	@echo "==> Issuing certificate for $(SAN)..."
	$(COMPOSE) exec step-ca step ca certificate \
		"$(SAN)" /tmp/$(SAN).crt /tmp/$(SAN).key \
		--provisioner admin \
		--provisioner-password-file /home/step/secrets/password \
		--ca-url https://localhost:9000 \
		--root /home/step/certs/root_ca.crt \
		--not-after 1h \
		--force
	@echo "==> Certificate issued for $(SAN)."
	@echo "    To inspect: make inspect-cert SAN=$(SAN)"

## Revoke a certificate by serial number
revoke-cert:
	@if [ -z "$(SERIAL)" ]; then \
		echo "Usage: make revoke-cert SERIAL=<hex-serial>"; \
		echo "Tip: get serial with 'openssl x509 -in cert.pem -noout -serial'"; \
		exit 1; \
	fi
	@echo "==> Revoking certificate with serial $(SERIAL)..."
	$(COMPOSE) exec step-ca step ca revoke $(SERIAL) \
		--provisioner admin \
		--provisioner-password-file /home/step/secrets/password \
		--ca-url https://localhost:9000 \
		--root /home/step/certs/root_ca.crt
	@echo "==> Certificate revoked."
