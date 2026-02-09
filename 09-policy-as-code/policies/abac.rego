# ABAC Policy - Attribute-Based Access Control
# =============================================
# Goes beyond roles: considers attributes of the user, resource,
# and environment to make fine-grained access decisions.
#
# Attributes considered:
#   - User: department, clearance_level
#   - Resource: type, department, sensitivity
#   - Action: read, write, delete
#
# Input format:
#   {
#     "user": "carol",
#     "department": "finance",
#     "clearance_level": "confidential",
#     "action": "read",
#     "resource": {
#       "type": "report",
#       "department": "finance",
#       "sensitivity": "confidential"
#     }
#   }

package abac

import rego.v1

# Default deny
default allow := false

# Sensitivity levels (ordered from lowest to highest)
sensitivity_levels := {
    "public": 0,
    "internal": 1,
    "confidential": 2,
    "restricted": 3,
}

# Rule 1: Allow read if user is in the same department as the resource
# AND has sufficient clearance for the sensitivity level.
allow if {
    input.action == "read"

    # Same department check
    input.department == input.resource.department

    # Clearance check: user's clearance >= resource sensitivity
    user_level := sensitivity_levels[input.clearance_level]
    resource_level := sensitivity_levels[input.resource.sensitivity]
    user_level >= resource_level
}

# Rule 2: Public resources are readable by everyone
allow if {
    input.action == "read"
    input.resource.sensitivity == "public"
}

# Rule 3: Write access requires same department + confidential clearance minimum
allow if {
    input.action == "write"
    input.department == input.resource.department

    user_level := sensitivity_levels[input.clearance_level]
    user_level >= sensitivity_levels["confidential"]
}

# Deny reasons for debugging
deny_reasons contains reason if {
    input.action == "read"
    input.department != input.resource.department
    input.resource.sensitivity != "public"
    reason := sprintf("department mismatch: user=%s, resource=%s",
        [input.department, input.resource.department])
}

deny_reasons contains reason if {
    user_level := sensitivity_levels[input.clearance_level]
    resource_level := sensitivity_levels[input.resource.sensitivity]
    user_level < resource_level
    reason := sprintf("insufficient clearance: user=%s, required=%s",
        [input.clearance_level, input.resource.sensitivity])
}
