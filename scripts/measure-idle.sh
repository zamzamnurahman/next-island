#!/usr/bin/env bash
# Launches the bundled app and checks it stays within its idle budget.
#
#   ./scripts/measure-idle.sh [seconds] [max-avg-cpu-percent] [max-rss-mb]
#
# Defaults: 30 s, 1.0 % CPU, 80 MB. Exits non-zero over budget, so it can gate
# a release. The plan asks for "minimal CPU usage when idle"; this is the
# number that phrase is held to.
set -euo pipefail

DURATION="${1:-30}"
MAX_CPU="${2:-1.0}"
MAX_RSS_MB="${3:-80}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/NexIsland.app"

[[ -d "$APP" ]] || "$ROOT/scripts/make-app.sh" release >/dev/null

pkill -f "NexIsland.app/Contents/MacOS/NexIsland" 2>/dev/null || true
sleep 1
open "$APP"
# Launch work — opening the store, Automation checks, first layout — is not
# idle, and a 5 s settle let it leak into the average (5% instead of 0.5%).
sleep 15
PID="$(pgrep -f "NexIsland.app/Contents/MacOS/NexIsland" | head -1)"

leak_count() { leaks "$PID" 2>/dev/null | sed -nE 's/^Process [0-9]+: ([0-9]+) leaks.*/\1/p'; }
LEAKS_BEFORE="$(leak_count || true)"

SAMPLES=$(( DURATION / 3 ))
# `top` pads its columns; the first reading is a since-launch average, so it
# is dropped.
CPU_LINES="$(top -l $(( SAMPLES + 1 )) -s 3 -pid "$PID" -stats cpu \
    | awk '/^[[:space:]]*[0-9]+(\.[0-9]+)?[[:space:]]*$/ { print $1 }' | tail -n "$SAMPLES")"
[[ -n "$CPU_LINES" ]] || { echo "Could not read CPU usage from top"; exit 2; }
AVG_CPU="$(echo "$CPU_LINES" | awk '{ s += $1 } END { printf "%.2f", s / NR }')"
PEAK_CPU="$(echo "$CPU_LINES" | sort -n | tail -1)"
RSS_MB="$(ps -o rss= -p "$PID" | awk '{ printf "%.1f", $1 / 1024 }')"
THREADS="$(ps -M -p "$PID" | tail -n +2 | wc -l | tr -d ' ')"

echo "Idle over ${DURATION}s: avg CPU ${AVG_CPU}% (peak ${PEAK_CPU}%), RSS ${RSS_MB} MB, ${THREADS} threads"

FAIL=0
awk -v a="$AVG_CPU" -v m="$MAX_CPU" 'BEGIN { exit !(a > m) }' && { echo "FAIL: average CPU above ${MAX_CPU}%"; FAIL=1; }
awk -v a="$RSS_MB" -v m="$MAX_RSS_MB" 'BEGIN { exit !(a > m) }' && { echo "FAIL: memory above ${MAX_RSS_MB} MB"; FAIL=1; }

# What matters is growth. On macOS 26 the system's own AppIntents framework
# leaves three NSXPCConnection retain cycles (~288 nodes, ~18 KB) in every
# AppKit app at launch; that is a constant, not NexIsland's. A count that
# rises while the app sits idle is.
LEAKS_AFTER="$(leak_count || true)"
if [[ -n "$LEAKS_BEFORE" && -n "$LEAKS_AFTER" ]]; then
    echo "Leaks: ${LEAKS_BEFORE} at settle, ${LEAKS_AFTER} after ${DURATION}s idle"
    if (( LEAKS_AFTER > LEAKS_BEFORE )); then
        echo "FAIL: leaked memory grew while idle"; FAIL=1
    fi
fi

[[ $FAIL == 0 ]] && echo "PASS"
exit $FAIL
