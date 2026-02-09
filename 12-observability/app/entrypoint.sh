#!/usr/bin/env bash
# Entrypoint: starts both the event generator and the metrics HTTP server
set -euo pipefail

echo "[entrypoint] Starting event generator and metrics server..."

# Initialize metrics file
cat > /tmp/metrics <<'METRICS'
# HELP auth_events_total Total authentication events by type
# TYPE auth_events_total counter
# HELP access_events_total Total access events by service and status
# TYPE access_events_total counter
# HELP active_sessions Current number of active sessions
# TYPE active_sessions gauge
active_sessions 0
# HELP impossible_travel_events_total Count of impossible travel detections
# TYPE impossible_travel_events_total counter
impossible_travel_events_total 0
METRICS

# Start the metrics HTTP server in the background
/usr/local/bin/metrics-server.sh &

# Start the event generator (foreground, keeps the container alive)
exec /usr/local/bin/event-generator.sh
