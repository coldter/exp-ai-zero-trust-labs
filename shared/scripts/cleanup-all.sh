#!/usr/bin/env bash
# cleanup-all.sh -- Tear down every lab by finding docker-compose.yml files
#                   and running `docker compose down -v` in each directory.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COURSE_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "===== Cleaning up all labs ====="

found=0
for compose_file in "$COURSE_DIR"/*/docker-compose.yml; do
  [[ -f "$compose_file" ]] || continue
  lab_dir="$(dirname "$compose_file")"
  lab_name="$(basename "$lab_dir")"
  echo ""
  echo "--- Tearing down: $lab_name ---"
  (cd "$lab_dir" && docker compose down -v --remove-orphans 2>/dev/null) || {
    echo "  Warning: failed to tear down $lab_name (may not be running)"
  }
  ((found++)) || true
done

if [[ "$found" -eq 0 ]]; then
  echo "No running labs found."
else
  echo ""
  echo "Cleaned up $found lab(s)."
fi

# Remove the shared network if it exists
echo ""
echo "--- Removing shared network (if present) ---"
docker network rm zero-trust-lab-net 2>/dev/null && echo "  Removed zero-trust-lab-net" || echo "  Network zero-trust-lab-net not found or already removed"

echo ""
echo "===== Cleanup complete ====="
