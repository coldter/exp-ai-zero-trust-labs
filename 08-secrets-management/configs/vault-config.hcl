# Vault Server Configuration (File Backend)
# ==========================================
# This is a production-like configuration using file storage.
# In the lab we use dev mode by default, but you can switch to this
# config to practice init/unseal workflows.

# Storage backend: file-based (simple, single-node)
# In production you'd use Consul, Raft, or a cloud backend.
storage "file" {
  path = "/vault/data"
}

# HTTP listener (no TLS for lab simplicity)
# In production, ALWAYS enable TLS.
listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = 1  # Only for lab! Enable TLS in production.
}

# Vault API address (how Vault advertises itself)
api_addr = "http://127.0.0.1:8200"

# Disable memory locking (for Docker compatibility)
# In production on Linux, set this to false and grant IPC_LOCK capability.
disable_mlock = true

# UI enabled for learning
ui = true

# Telemetry (optional, for observability lab integration)
telemetry {
  disable_hostname = true
}
