#!/usr/bin/env bash
# Containment actions for incident response
set -euo pipefail

AUTH_URL="http://localhost:8080"
API_URL="http://localhost:8081"
STATE_DIR="$(dirname "$0")/../.drill-state"
ACTION="${1:-help}"

case "$ACTION" in
  revoke-token)
    TOKEN="${2:-}"
    if [ -z "$TOKEN" ]; then
      echo "Usage: $0 revoke-token <token>"
      exit 1
    fi
    # Get admin token first
    ADMIN_TOKEN=$(curl -sf "$AUTH_URL/auth/login" \
      -H "Content-Type: application/json" \
      -d '{"username":"alice","password":"alice123"}' | jq -r '.token')

    RESULT=$(curl -sf -X POST "$AUTH_URL/auth/revoke" \
      -H "Content-Type: application/json" \
      -H "Authorization: Bearer $ADMIN_TOKEN" \
      -d "{\"token\":\"$TOKEN\"}")
    echo "[+] Token revocation result:"
    echo "$RESULT" | jq .
    date -u +%Y-%m-%dT%H:%M:%SZ > "$STATE_DIR/containment-time"
    ;;

  revoke-user)
    USERNAME="${2:-}"
    if [ -z "$USERNAME" ]; then
      echo "Usage: $0 revoke-user <username>"
      exit 1
    fi
    ADMIN_TOKEN=$(curl -sf "$AUTH_URL/auth/login" \
      -H "Content-Type: application/json" \
      -d '{"username":"alice","password":"alice123"}' | jq -r '.token')

    RESULT=$(curl -sf -X POST "$AUTH_URL/auth/revoke-user" \
      -H "Content-Type: application/json" \
      -H "Authorization: Bearer $ADMIN_TOKEN" \
      -d "{\"username\":\"$USERNAME\"}")
    echo "[+] User session revocation result:"
    echo "$RESULT" | jq .
    date -u +%Y-%m-%dT%H:%M:%SZ > "$STATE_DIR/containment-time"
    ;;

  show-sessions)
    echo "[*] Active sessions:"
    curl -sf "$AUTH_URL/auth/active-sessions" | jq .
    ;;

  isolate-service)
    SERVICE="${2:-}"
    if [ -z "$SERVICE" ]; then
      echo "Usage: $0 isolate-service <container-name>"
      exit 1
    fi
    echo "[*] Isolating service: $SERVICE"
    docker network disconnect ir-net "$SERVICE" 2>/dev/null && \
      echo "[+] $SERVICE disconnected from network" || \
      echo "[!] Failed to isolate $SERVICE (may already be isolated)"
    date -u +%Y-%m-%dT%H:%M:%SZ > "$STATE_DIR/containment-time"
    ;;

  help|*)
    echo "Containment Actions:"
    echo "  $0 revoke-token <token>         Revoke a specific token"
    echo "  $0 revoke-user <username>       Revoke all sessions for a user"
    echo "  $0 show-sessions                List active sessions"
    echo "  $0 isolate-service <container>  Disconnect a container from the network"
    ;;
esac
