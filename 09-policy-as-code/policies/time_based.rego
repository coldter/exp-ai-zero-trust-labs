# Time-Based Access Policy
# ========================
# Restricts certain actions to business hours (9:00-17:00 UTC).
# Demonstrates how OPA can use built-in functions for time evaluation.
#
# Rules:
#   - "deploy" actions are only allowed during business hours (M-F, 9-17 UTC)
#   - "read" actions are always allowed (no time restriction)
#   - Maintenance windows can override business hours
#
# Input format:
#   {
#     "user": "alice",
#     "role": "developer",
#     "action": "deploy",
#     "override_maintenance_window": false
#   }

package timebased

import rego.v1

default allow := false

# Read actions are always allowed (no time restriction)
allow if {
    input.action == "read"
}

# Deploy actions are restricted to business hours
allow if {
    input.action == "deploy"
    is_business_hours
}

# Maintenance window override: allow deploys anytime if explicitly flagged
allow if {
    input.action == "deploy"
    input.override_maintenance_window == true
}

# Non-deploy write actions allowed during business hours
allow if {
    input.action in {"write", "update", "create"}
    is_business_hours
}

# Check if current time is within business hours (M-F, 9-17 UTC)
is_business_hours if {
    now := time.now_ns()
    day := time.weekday(now)

    # Monday through Friday
    day in {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday"}

    # Extract the hour (UTC)
    clock := time.clock([now, "UTC"])
    hour := clock[0]

    # Between 9:00 and 17:00 UTC
    hour >= 9
    hour < 17
}

# Informational: tell the caller whether we're in business hours
in_business_hours := is_business_hours

# Deny reasons
deny_reasons contains reason if {
    input.action == "deploy"
    not is_business_hours
    not input.override_maintenance_window
    reason := "deploy actions are only allowed during business hours (M-F, 9-17 UTC)"
}
