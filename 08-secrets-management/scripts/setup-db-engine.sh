#!/usr/bin/env bash
# =============================================================
# setup-db-engine.sh - Configure Vault Database Secrets Engine
# =============================================================
# Sets up Vault to generate dynamic PostgreSQL credentials.
# Each credential set is unique and auto-expires after the TTL.
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-root-token}"

vault_api() {
    local method="$1" path="$2" data="${3:-}"
    if [ -n "$data" ]; then
        curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
            --request "$method" \
            --data "$data" \
            "$VAULT_ADDR/v1/$path" 2>/dev/null || true
    else
        curl -sf --header "X-Vault-Token: $VAULT_TOKEN" \
            --request "$method" \
            "$VAULT_ADDR/v1/$path" 2>/dev/null || true
    fi
}

# Enable the database secrets engine
echo "  Enabling database secrets engine..."
vault_api POST "sys/mounts/database" '{"type": "database"}'

# Configure the PostgreSQL connection
# Vault uses this connection to CREATE and REVOKE dynamic users.
echo "  Configuring PostgreSQL connection..."
vault_api POST "database/config/postgres" '{
    "plugin_name": "postgresql-database-plugin",
    "allowed_roles": ["app-role", "readonly-role"],
    "connection_url": "postgresql://{{username}}:{{password}}@postgres:5432/appdb?sslmode=disable",
    "username": "vault_admin",
    "password": "vault_admin_password"
}'

# Create a role that generates dynamic credentials
# - default_ttl: credentials live for 1 minute (short for demo)
# - max_ttl: credentials can be renewed up to 5 minutes
# - creation_statements: SQL to create the temporary user
# - revocation_statements: SQL to revoke when lease expires
echo "  Creating database role: app-role (TTL: 1m, max: 5m)..."
vault_api POST "database/roles/app-role" '{
    "db_name": "postgres",
    "creation_statements": [
        "CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '"'"'{{password}}'"'"' VALID UNTIL '"'"'{{expiration}}'"'"';",
        "GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO \"{{name}}\";"
    ],
    "revocation_statements": [
        "REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM \"{{name}}\";",
        "DROP ROLE IF EXISTS \"{{name}}\";"
    ],
    "default_ttl": "1m",
    "max_ttl": "5m"
}'

# Create a read-only role for monitoring/reporting
echo "  Creating database role: readonly-role (TTL: 2m, max: 10m)..."
vault_api POST "database/roles/readonly-role" '{
    "db_name": "postgres",
    "creation_statements": [
        "CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '"'"'{{password}}'"'"' VALID UNTIL '"'"'{{expiration}}'"'"';",
        "GRANT SELECT ON ALL TABLES IN SCHEMA public TO \"{{name}}\";"
    ],
    "revocation_statements": [
        "REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM \"{{name}}\";",
        "DROP ROLE IF EXISTS \"{{name}}\";"
    ],
    "default_ttl": "2m",
    "max_ttl": "10m"
}'

echo "  Database secrets engine configured successfully"
