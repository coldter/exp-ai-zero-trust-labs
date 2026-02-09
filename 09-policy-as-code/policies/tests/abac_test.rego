# ABAC Policy Tests
# =================
# Tests for the abac package (abac.rego).

package abac_test

import rego.v1

import data.abac

# --- Same department, sufficient clearance ---

test_finance_reads_finance_internal if {
    abac.allow with input as {
        "user": "carol",
        "department": "finance",
        "clearance_level": "internal",
        "action": "read",
        "resource": {
            "type": "report",
            "department": "finance",
            "sensitivity": "internal",
        },
    }
}

test_finance_reads_finance_confidential if {
    abac.allow with input as {
        "user": "carol",
        "department": "finance",
        "clearance_level": "confidential",
        "action": "read",
        "resource": {
            "type": "report",
            "department": "finance",
            "sensitivity": "confidential",
        },
    }
}

# --- Cross-department denied ---

test_engineering_cannot_read_finance_confidential if {
    not abac.allow with input as {
        "user": "dave",
        "department": "engineering",
        "clearance_level": "confidential",
        "action": "read",
        "resource": {
            "type": "report",
            "department": "finance",
            "sensitivity": "confidential",
        },
    }
}

# --- Insufficient clearance ---

test_internal_clearance_cannot_read_confidential if {
    not abac.allow with input as {
        "user": "carol",
        "department": "finance",
        "clearance_level": "internal",
        "action": "read",
        "resource": {
            "type": "report",
            "department": "finance",
            "sensitivity": "confidential",
        },
    }
}

# --- Public resources ---

test_anyone_can_read_public if {
    abac.allow with input as {
        "user": "anyone",
        "department": "marketing",
        "clearance_level": "public",
        "action": "read",
        "resource": {
            "type": "page",
            "department": "engineering",
            "sensitivity": "public",
        },
    }
}

# --- Write access ---

test_finance_can_write_with_confidential_clearance if {
    abac.allow with input as {
        "user": "carol",
        "department": "finance",
        "clearance_level": "confidential",
        "action": "write",
        "resource": {
            "type": "report",
            "department": "finance",
            "sensitivity": "internal",
        },
    }
}

test_finance_cannot_write_with_internal_clearance if {
    not abac.allow with input as {
        "user": "carol",
        "department": "finance",
        "clearance_level": "internal",
        "action": "write",
        "resource": {
            "type": "report",
            "department": "finance",
            "sensitivity": "internal",
        },
    }
}
