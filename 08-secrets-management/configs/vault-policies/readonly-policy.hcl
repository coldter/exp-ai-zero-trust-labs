# Read-Only Policy
# ================
# This policy is for monitoring or auditing tools that need
# to read secrets but never modify them.
# Demonstrates the principle of least privilege.

# Read-only access to KV secrets
path "secret/data/*" {
  capabilities = ["read", "list"]
}

# Read-only access to KV metadata (versions, etc.)
path "secret/metadata/*" {
  capabilities = ["read", "list"]
}

# Can list database roles (but not generate credentials)
path "database/roles/*" {
  capabilities = ["read", "list"]
}

# Can read Transit key info (but not encrypt/decrypt)
path "transit/keys/*" {
  capabilities = ["read", "list"]
}

# Can look up own token
path "auth/token/lookup-self" {
  capabilities = ["read"]
}
