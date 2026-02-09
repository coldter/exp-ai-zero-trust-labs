# App Policy
# ==========
# This policy grants a service the minimum permissions it needs:
# - Read dynamic database credentials
# - Encrypt/decrypt data with the Transit engine
# - Read its own KV secrets
#
# Principle: Least Privilege -- the app can only access what it needs.

# Allow reading dynamic database credentials for the "app-role"
# The app calls this path to get a temporary Postgres username/password.
path "database/creds/app-role" {
  capabilities = ["read"]
}

# Allow encrypting data with the Transit engine
# The app sends plaintext, Vault returns ciphertext.
# The app never sees the encryption key.
path "transit/encrypt/my-app-key" {
  capabilities = ["update"]
}

# Allow decrypting data with the Transit engine
path "transit/decrypt/my-app-key" {
  capabilities = ["update"]
}

# Allow reading KV secrets under myapp/*
# The app can read its own configuration secrets.
path "secret/data/myapp/*" {
  capabilities = ["read"]
}

# Allow the app to renew its own token
# Important for long-running services to keep their Vault session alive.
path "auth/token/renew-self" {
  capabilities = ["update"]
}

# Allow the app to look up its own token info
path "auth/token/lookup-self" {
  capabilities = ["read"]
}
