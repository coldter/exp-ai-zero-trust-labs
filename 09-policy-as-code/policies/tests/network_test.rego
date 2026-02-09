# Network Policy Tests
# ====================
# Tests for the network package (network.rego).

package network_test

import rego.v1

import data.network

# --- Allowed paths ---

test_frontend_to_api_gateway if {
    network.allow with input as {
        "source": "frontend",
        "destination": "api-gateway",
        "port": 8080,
    }
}

test_api_gateway_to_user_service if {
    network.allow with input as {
        "source": "api-gateway",
        "destination": "user-service",
        "port": 8080,
    }
}

test_api_gateway_to_payment_service if {
    network.allow with input as {
        "source": "api-gateway",
        "destination": "payment-service",
        "port": 8080,
    }
}

test_user_service_to_database if {
    network.allow with input as {
        "source": "user-service",
        "destination": "database",
        "port": 5432,
    }
}

test_payment_service_to_database if {
    network.allow with input as {
        "source": "payment-service",
        "destination": "database",
        "port": 5432,
    }
}

# --- Denied paths ---

test_frontend_cannot_reach_database if {
    not network.allow with input as {
        "source": "frontend",
        "destination": "database",
        "port": 5432,
    }
}

test_frontend_cannot_reach_payment if {
    not network.allow with input as {
        "source": "frontend",
        "destination": "payment-service",
        "port": 8080,
    }
}

test_user_service_cannot_reach_payment if {
    not network.allow with input as {
        "source": "user-service",
        "destination": "payment-service",
        "port": 8080,
    }
}

# --- Wrong port denied ---

test_frontend_to_api_wrong_port if {
    not network.allow with input as {
        "source": "frontend",
        "destination": "api-gateway",
        "port": 5432,
    }
}
