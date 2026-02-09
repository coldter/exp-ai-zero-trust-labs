#!/usr/bin/env bash
# Generate post-mortem report template
set -euo pipefail

STATE_DIR="$(dirname "$0")/../.drill-state"
DRILL="${1:-1}"
OUTPUT="$(dirname "$0")/../runbooks/postmortem-drill-${DRILL}-$(date +%Y%m%d-%H%M%S).md"

mkdir -p "$(dirname "$OUTPUT")"

cat > "$OUTPUT" <<'POSTMORTEM'
# Post-Incident Report

## Incident Summary

| Field | Value |
|:------|:------|
| **Incident ID** | IR-YYYY-NNN |
| **Date** | YYYY-MM-DD |
| **Severity** | P1 / P2 / P3 |
| **Duration** | Xm Ys |
| **Status** | Resolved / Monitoring |

## Timeline

| Time (UTC) | Event |
|:-----------|:------|
| HH:MM:SS | First anomalous activity detected |
| HH:MM:SS | Alert fired / Incident declared |
| HH:MM:SS | Containment action taken |
| HH:MM:SS | Root cause identified |
| HH:MM:SS | All-clear / Incident resolved |

## Detection

- **How was the incident detected?** (automated alert, manual observation, external report)
- **What was the detection signal?**
- **Time to detect (MTTD):**

## Impact

- **What was affected?** (users, services, data)
- **Blast radius:** (what the attacker could access vs what they actually accessed)
- **Data exposure:** (what data was accessed/exfiltrated)

## Root Cause

- **What was the root cause?**
- **How did the attacker gain access?**
- **What controls failed?**

## Containment & Resolution

- **What containment actions were taken?**
- **Time to contain (MTTC):**
- **How was the incident resolved?**

## What Went Well

-
-
-

## What Needs Improvement

-
-
-

## Action Items

| Action | Owner | Priority | Due Date |
|:-------|:------|:---------|:---------|
| | | | |
| | | | |

## Lessons Learned

-
-
POSTMORTEM

echo "[+] Post-mortem template generated: $OUTPUT"
echo "    Edit it with your findings from Drill $DRILL"
