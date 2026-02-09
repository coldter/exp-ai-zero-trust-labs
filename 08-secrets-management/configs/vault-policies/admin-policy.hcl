# Admin Policy
# ============
# This policy grants full administrative access to Vault.
# In production, this would be tightly controlled and audited.
# Only human operators should have this policy, never applications.

# Full access to all KV secrets
path "secret/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# Manage the database secrets engine
path "database/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# Manage the Transit secrets engine
path "transit/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# Manage the PKI secrets engine
path "pki/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# Manage auth methods
path "auth/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# Manage policies
path "sys/policies/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# Manage leases (revoke, renew)
path "sys/leases/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

# View system health
path "sys/health" {
  capabilities = ["read"]
}

# Manage audit devices
path "sys/audit/*" {
  capabilities = ["create", "read", "update", "delete", "list", "sudo"]
}

# Manage mounts (enable/disable secrets engines)
path "sys/mounts/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
