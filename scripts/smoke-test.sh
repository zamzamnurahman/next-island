#!/usr/bin/env bash
# End-to-end check of the real bundle on this Mac: it launches, it places a
# window above the menu bar flush with the top of the screen, and it opens the
# dashboard at the expected size on every tab.
#
# Complements the unit tests, which render every view but never run the app.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/NexIsland.app"
[[ -d "$APP" ]] || "$ROOT/scripts/make-app.sh" release >/dev/null

PROBE="$(mktemp -d)/probe.swift"
cat > "$PROBE" <<'SWIFT'
import CoreGraphics
import Foundation
let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
for w in windows where (w[kCGWindowOwnerName as String] as? String) == "NexIsland" {
    guard let b = w[kCGWindowBounds as String] as? [String: CGFloat], (w[kCGWindowLayer as String] as? Int) ?? 0 > 24 else { continue }
    print("\(w[kCGWindowLayer as String] as? Int ?? -1) \(Int(b["X"] ?? 0)) \(Int(b["Y"] ?? 0)) \(Int(b["Width"] ?? 0)) \(Int(b["Height"] ?? 0))")
}
SWIFT
swiftc -O "$PROBE" -o "${PROBE%.swift}" 2>/dev/null
probe() { "${PROBE%.swift}"; }

launch() {
    pkill -f "NexIsland.app/Contents/MacOS/NexIsland" 2>/dev/null || true
    sleep 1
    open -n "$APP" --args "$@"
    for _ in {1..20}; do
        [[ -n "$(probe)" ]] && return 0
        sleep 0.5
    done
    echo "FAIL: no island window after launch ($*)"; exit 1
}

FAILURES=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; FAILURES=$((FAILURES + 1)); fi; }

echo "Compact"
launch
read -r LAYER X Y W H <<< "$(probe | head -1)"
check "window above the menu bar (layer $LAYER > 24)" "[[ $LAYER -gt 24 ]]"
check "flush with the top of the screen or below the menu bar (y=$Y)" "[[ $Y -le 40 ]]"
check "compact bar is a bar (${W}x${H})" "[[ $W -gt $H && $H -le 40 ]]"

for TAB in today tasks calendar pomodoro music notes weather system clipboard; do
    launch --expanded "--tab=$TAB"
    read -r LAYER X Y W H <<< "$(probe | head -1)"
    check "dashboard opens on $TAB (${W}x${H})" "[[ $W -ge 600 && $H -ge 300 ]]"
    sleep 1
    pgrep -f "NexIsland.app/Contents/MacOS/NexIsland" >/dev/null || { echo "  FAIL $TAB crashed"; FAILURES=$((FAILURES + 1)); }
done

# Leave the app running normally, as it was before the test.
pkill -f "NexIsland.app/Contents/MacOS/NexIsland" 2>/dev/null || true
sleep 1
open "$APP" || echo "  note: could not relaunch the app afterwards"

if [[ $FAILURES -gt 0 ]]; then echo "$FAILURES check(s) failed"; exit 1; fi
echo "PASS"
