#!/usr/bin/env bash
# Display drill scores
set -euo pipefail

STATE_DIR="$(dirname "$0")/../.drill-state"

echo "============================================"
echo " Incident Response Drill Scorecard"
echo "============================================"
echo ""

for DRILL in 1 2 3; do
  DRILL_DIR="$STATE_DIR/drill-$DRILL"
  if [ -d "$DRILL_DIR" ]; then
    echo "── Drill $DRILL ──"
    START=$(cat "$DRILL_DIR/start-time" 2>/dev/null || echo "N/A")
    DETECT=$(cat "$DRILL_DIR/detect-time" 2>/dev/null || echo "N/A")
    CONTAIN=$(cat "$DRILL_DIR/contain-time" 2>/dev/null || echo "N/A")

    echo "  Started:    $START"
    echo "  Detected:   $DETECT"
    echo "  Contained:  $CONTAIN"

    if [ "$START" != "N/A" ] && [ "$DETECT" != "N/A" ]; then
      START_EPOCH=$(date -d "$START" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$START" +%s 2>/dev/null || echo 0)
      DETECT_EPOCH=$(date -d "$DETECT" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$DETECT" +%s 2>/dev/null || echo 0)
      if [ "$START_EPOCH" -gt 0 ] && [ "$DETECT_EPOCH" -gt 0 ]; then
        MTTD=$((DETECT_EPOCH - START_EPOCH))
        echo "  MTTD:       ${MTTD}s (Mean Time To Detect)"
      fi
    fi

    if [ "$DETECT" != "N/A" ] && [ "$CONTAIN" != "N/A" ]; then
      DETECT_EPOCH=$(date -d "$DETECT" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$DETECT" +%s 2>/dev/null || echo 0)
      CONTAIN_EPOCH=$(date -d "$CONTAIN" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$CONTAIN" +%s 2>/dev/null || echo 0)
      if [ "$DETECT_EPOCH" -gt 0 ] && [ "$CONTAIN_EPOCH" -gt 0 ]; then
        MTTC=$((CONTAIN_EPOCH - DETECT_EPOCH))
        echo "  MTTC:       ${MTTC}s (Mean Time To Contain)"
      fi
    fi

    if [ "$START" != "N/A" ] && [ "$CONTAIN" != "N/A" ]; then
      START_EPOCH=$(date -d "$START" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$START" +%s 2>/dev/null || echo 0)
      CONTAIN_EPOCH=$(date -d "$CONTAIN" +%s 2>/dev/null || date -jf "%Y-%m-%dT%H:%M:%SZ" "$CONTAIN" +%s 2>/dev/null || echo 0)
      if [ "$START_EPOCH" -gt 0 ] && [ "$CONTAIN_EPOCH" -gt 0 ]; then
        TOTAL=$((CONTAIN_EPOCH - START_EPOCH))
        echo "  Total:      ${TOTAL}s (exposure window)"
      fi
    fi

    # Show notes if any
    if [ -f "$DRILL_DIR/notes" ]; then
      echo "  Notes:      $(cat "$DRILL_DIR/notes")"
    fi
    echo ""
  fi
done

if ! ls "$STATE_DIR"/drill-*/start-time >/dev/null 2>&1; then
  echo "  No drill results yet. Run: make drill-1"
fi

echo "============================================"
echo " Tip: Run drills multiple times to improve!"
echo "============================================"
