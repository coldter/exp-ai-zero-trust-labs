# RBAC Policy Tests
# =================
# Tests for the authz package (rbac.rego).
# Run with: opa test policies/ -v

package authz_test

import rego.v1

import data.authz

# --- Admin tests ---

test_admin_can_read if {
    authz.allow with input as {
        "user": "alice", "role": "admin",
        "action": "read", "resource": "documents",
    }
}

test_admin_can_create if {
    authz.allow with input as {
        "user": "alice", "role": "admin",
        "action": "create", "resource": "documents",
    }
}

test_admin_can_delete if {
    authz.allow with input as {
        "user": "alice", "role": "admin",
        "action": "delete", "resource": "documents",
    }
}

# --- Developer tests ---

test_developer_can_read if {
    authz.allow with input as {
        "user": "bob", "role": "developer",
        "action": "read", "resource": "documents",
    }
}

test_developer_can_update if {
    authz.allow with input as {
        "user": "bob", "role": "developer",
        "action": "update", "resource": "documents",
    }
}

test_developer_cannot_delete if {
    not authz.allow with input as {
        "user": "bob", "role": "developer",
        "action": "delete", "resource": "documents",
    }
}

# --- Viewer tests ---

test_viewer_can_read if {
    authz.allow with input as {
        "user": "carol", "role": "viewer",
        "action": "read", "resource": "documents",
    }
}

test_viewer_cannot_write if {
    not authz.allow with input as {
        "user": "carol", "role": "viewer",
        "action": "write", "resource": "documents",
    }
}

test_viewer_cannot_delete if {
    not authz.allow with input as {
        "user": "carol", "role": "viewer",
        "action": "delete", "resource": "documents",
    }
}

# --- Unknown role ---

test_unknown_role_denied if {
    not authz.allow with input as {
        "user": "eve", "role": "hacker",
        "action": "read", "resource": "documents",
    }
}

# --- Device posture ---

test_unhealthy_device_denied if {
    not authz.allow with input as {
        "user": "alice", "role": "admin",
        "action": "read", "resource": "documents",
        "device_posture": "unhealthy",
    }
}

test_healthy_device_allowed if {
    authz.allow with input as {
        "user": "alice", "role": "admin",
        "action": "read", "resource": "documents",
        "device_posture": "healthy",
    }
}
