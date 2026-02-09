#!/usr/bin/env bash
# Reconstruct incident timeline from logs
set -euo pipefail

LOKI_URL="http://localhost:3100"
LOOKBACK="${1:-15m}"

echo "============================================"
echo " Incident Timeline Reconstruction"
echo " Lookback: $LOOKBACK"
echo "============================================"
echo ""

echo "── Authentication Events ──"
curl -sf -G "$LOKI_URL/loki/api/v1/query_range" \
  --data-urlencode "query={service=\"auth-server\"}" \
  --data-urlencode "start=$(date -u -d "-${LOOKBACK}" +%s 2>/dev/null || date -u -v-${LOOKBACK} +%s)000000000" \
  --data-urlencode "limit=100" 2>/dev/null | \
  jq -r '.data.result[].values[] | .[1]' 2>/dev/null | \
  jq -r '[.timestamp, .event_type, .username // "N/A", .reason // .client_ip // ""] | @tsv' 2>/dev/null | \
  sort | head -50 || echo "(no auth events found - Loki may need more time to index)"

echo ""
echo "── Access Events ──"
curl -sf -G "$LOKI_URL/loki/api/v1/query_range" \
  --data-urlencode "query={service=\"api-service\"}" \
  --data-urlencode "start=$(date -u -d "-${LOOKBACK}" +%s 2>/dev/null || date -u -v-${LOOKBACK} +%s)000000000" \
  --data-urlencode "limit=100" 2>/dev/null | \
  jq -r '.data.result[].values[] | .[1]' 2>/dev/null | \
  jq -r '[.timestamp, .event_type, .username // "N/A", .resource // .path // "", .sensitivity // ""] | @tsv' 2>/dev/null | \
  sort | head -50 || echo "(no access events found)"

echo ""
echo "── Anomalies Detected ──"
curl -sf -G "$LOKI_URL/loki/api/v1/query_range" \
  --data-urlencode "query={service=~\".+\"} |= \"anomaly\"" \
  --data-urlencode "start=$(date -u -d "-${LOOKBACK}" +%s 2>/dev/null || date -u -v-${LOOKBACK} +%s)000000000" \
  --data-urlencode "limit=50" 2>/dev/null | \
  jq -r '.data.result[].values[] | .[1]' 2>/dev/null | \
  jq -r '[.timestamp, .anomaly_type // "unknown", .username // "N/A"] | @tsv' 2>/dev/null | \
  sort || echo "(no anomalies detected)"

echo ""
echo "── Containment Actions ──"
curl -sf -G "$LOKI_URL/loki/api/v1/query_range" \
  --data-urlencode "query={service=~\".+\"} |= \"revok\"" \
  --data-urlencode "start=$(date -u -d "-${LOOKBACK}" +%s 2>/dev/null || date -u -v-${LOOKBACK} +%s)000000000" \
  --data-urlencode "limit=50" 2>/dev/null | \
  jq -r '.data.result[].values[] | .[1]' 2>/dev/null | \
  jq -r '[.timestamp, .event_type, .revoked_user // .target_user // "N/A", .revoked_by // "N/A"] | @tsv' 2>/dev/null | \
  sort || echo "(no containment actions found)"

echo ""
echo "============================================"
echo " Tip: Open Grafana (localhost:3000) for visual timeline"
echo "============================================"
