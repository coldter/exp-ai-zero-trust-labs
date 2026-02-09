#!/usr/bin/env bash
# prereq-check.sh -- Verify that required tools are installed.
set -euo pipefail

PASS=0
FAIL=0
WARN=0

check_required() {
  local cmd="$1"
  local hint="${2:-}"
  if command -v "$cmd" &>/dev/null; then
    printf "  [PASS] %s (%s)\n" "$cmd" "$(command -v "$cmd")"
    ((PASS++)) || true
  else
    printf "  [FAIL] %s -- not found" "$cmd"
    [[ -n "$hint" ]] && printf " (%s)" "$hint"
    printf "\n"
    ((FAIL++)) || true
  fi
}

check_optional() {
  local cmd="$1"
  local hint="${2:-}"
  if command -v "$cmd" &>/dev/null; then
    printf "  [PASS] %s (%s)\n" "$cmd" "$(command -v "$cmd")"
    ((PASS++)) || true
  else
    printf "  [WARN] %s -- not found (optional)" "$cmd"
    [[ -n "$hint" ]] && printf " (%s)" "$hint"
    printf "\n"
    ((WARN++)) || true
  fi
}

echo "===== Zero Trust Course: Prerequisite Check ====="
echo ""
echo "Required tools:"
check_required docker "https://docs.docker.com/get-docker/"

# docker compose is a subcommand; command -v won't find it. Check explicitly.
if docker compose version &>/dev/null 2>&1; then
  printf "  [PASS] docker compose (%s)\n" "$(docker compose version --short 2>/dev/null || echo 'v2')"
  ((PASS++)) || true
else
  printf "  [FAIL] docker compose -- not found (install docker-compose-plugin)\n"
  ((FAIL++)) || true
fi

check_required wg "wireguard-tools: apt install wireguard-tools / brew install wireguard-tools"
check_required openssl "apt install openssl"
check_required curl "apt install curl"
check_required jq "apt install jq / brew install jq"

echo ""
echo "Optional tools:"
check_optional k3d "https://k3d.io -- needed for labs 06, 09, 11"
check_optional kind "alternative to k3d"
check_optional step "step CLI: https://smallstep.com/docs/step-cli/installation/"
check_optional kubectl "https://kubernetes.io/docs/tasks/tools/"

echo ""
echo "-----"
printf "Results: %d passed, %d failed, %d optional missing\n" "$PASS" "$FAIL" "$WARN"

if [[ "$FAIL" -gt 0 ]]; then
  echo ""
  echo "Install the missing required tools before starting the labs."
  exit 1
else
  echo ""
  echo "All required tools are installed. You are ready to begin."
  exit 0
fi
