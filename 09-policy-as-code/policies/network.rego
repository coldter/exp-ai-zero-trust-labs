# Network Access Policy
# =====================
# Controls network-level access between services.
# Demonstrates how OPA can enforce microsegmentation rules.
#
# Rules:
#   - frontend can talk to api-gateway only
#   - api-gateway can talk to user-service and payment-service
#   - payment-service can talk to database
#   - user-service can talk to database
#   - No direct frontend-to-database access
#
# Input format:
#   {
#     "source": "frontend",
#     "destination": "api-gateway",
#     "port": 8080
#   }

package network

import rego.v1

default allow := false

# Allowed communication paths (service mesh / microsegmentation)
# Each entry: [source, destination, allowed_ports]
allowed_paths := [
    {"src": "frontend",        "dst": "api-gateway",     "ports": {80, 443, 8080}},
    {"src": "api-gateway",     "dst": "user-service",    "ports": {8080}},
    {"src": "api-gateway",     "dst": "payment-service", "ports": {8080}},
    {"src": "user-service",    "dst": "database",        "ports": {5432}},
    {"src": "payment-service", "dst": "database",        "ports": {5432}},
]

# Allow if source -> destination on the specified port is in the allowed paths
allow if {
    some path in allowed_paths
    path.src == input.source
    path.dst == input.destination
    input.port in path.ports
}

# List all services a given source can reach
reachable[dest] if {
    some path in allowed_paths
    path.src == input.source
    dest := path.dst
}

# Deny reason
deny_reasons contains reason if {
    not allow
    reason := sprintf("%s -> %s:%d is not allowed by network policy",
        [input.source, input.destination, input.port])
}
