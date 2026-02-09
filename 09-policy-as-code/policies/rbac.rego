# RBAC Policy - Role-Based Access Control
# ========================================
# Maps roles to permissions, then checks if the user's role
# has the required permission for the requested action/resource.
#
# Roles:
#   admin     -> create, read, update, delete on all resources
#   developer -> create, read, update on all resources
#   viewer    -> read on all resources
#
# Input format:
#   {"user": "alice", "role": "admin", "action": "read", "resource": "documents"}

package authz

import rego.v1

# Default deny: if no rule allows, access is denied.
# This is the zero-trust principle: deny by default.
default allow := false

# Role-to-permissions mapping
# Each role has a set of allowed actions.
role_permissions := {
    "admin":     {"create", "read", "update", "delete"},
    "developer": {"create", "read", "update"},
    "viewer":    {"read"},
}

# Allow if the user's role includes the requested action.
allow if {
    # Look up the permissions for the user's role
    perms := role_permissions[input.role]

    # Check if the requested action is in the permission set
    input.action in perms

    # Optionally check device posture (defense in depth)
    not device_unhealthy
}

# Device posture check: deny if device is explicitly unhealthy
device_unhealthy if {
    input.device_posture == "unhealthy"
}

# Helper: get the user's allowed actions (useful for debugging)
allowed_actions[action] if {
    perms := role_permissions[input.role]
    action := perms[_]
}

# Deny reason: helps with debugging and audit logging
deny_reasons contains reason if {
    not role_permissions[input.role]
    reason := sprintf("unknown role: %s", [input.role])
}

deny_reasons contains reason if {
    perms := role_permissions[input.role]
    not input.action in perms
    reason := sprintf("role '%s' cannot perform '%s'", [input.role, input.action])
}

deny_reasons contains reason if {
    device_unhealthy
    reason := "device posture is unhealthy"
}
