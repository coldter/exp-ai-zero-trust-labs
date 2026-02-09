#!/usr/bin/env bash
# =============================================================================
# Minimal HTTP server that serves Prometheus metrics and an alert webhook sink.
# Uses ncat (from nmap) to handle HTTP requests.
# =============================================================================
set -euo pipefail

METRICS_FILE="/tmp/metrics"
ALERT_LOG="/var/log/app/alerts-received.log"
PORT=8080

echo "[metrics-server] Listening on port $PORT..."

while true; do
    # Use ncat to listen for one HTTP request, then respond
    # The request is read, and we respond based on the path
    ncat -l -p "$PORT" -c '
        read -r request_line
        # Parse the HTTP method and path
        method=$(echo "$request_line" | cut -d" " -f1)
        path=$(echo "$request_line" | cut -d" " -f2)

        # Read remaining headers (discard them)
        while read -r header && [ "$header" != "" ] && [ "$header" != "$'"'"'\r'"'"'" ]; do
            # Check for Content-Length to read body later
            case "$header" in
                Content-Length:*|content-length:*)
                    content_length=$(echo "$header" | tr -d "\r" | cut -d" " -f2)
                    ;;
            esac
            # Break on empty line (end of headers)
            if [ "$(echo "$header" | tr -d "\r\n")" = "" ]; then
                break
            fi
        done

        case "$path" in
            /metrics)
                body=$(cat /tmp/metrics 2>/dev/null || echo "# No metrics yet")
                length=${#body}
                printf "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" "$length" "$body"
                ;;
            /alert-sink)
                # Read POST body if present
                if [ -n "${content_length:-}" ] && [ "${content_length:-0}" -gt 0 ]; then
                    body=$(head -c "$content_length")
                    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Alert received: $body" >> /var/log/app/alerts-received.log
                fi
                response="OK"
                printf "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: close\r\n\r\nOK"
                ;;
            /healthy)
                printf "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: close\r\n\r\nOK"
                ;;
            *)
                printf "HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 9\r\nConnection: close\r\n\r\nNot Found"
                ;;
        esac
    ' 2>/dev/null || true
done
