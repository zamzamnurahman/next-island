# NexIsland — Architecture and Technical Decisions

Phase 1. Each decision below has a cost; the cost is written down so a later
phase can reverse it deliberately rather than by accident.

---

## 1. SwiftPM multi-module package, not an `.xcodeproj`

**Decision.** The app is a Swift package with five targets and two test targets.

**Why.** The plan calls for a modular architecture where "each feature must be
independently maintainable" and features "avoid unnecessary dependencies"
between each other. Target boundaries make that a compile error rather than a
code-review note: `NexIslandShell` physically cannot reach into
`NexIslandWindow`. It also means the whole project builds and tests from the
terminal — `swift build`, `swift test` — which is what makes CI and automated
verification cheap.

**Cost.** `swift run` produces an unbundled binary, so anything needing
`Info.plist` keys (notifications, EventKit) has to go through
`scripts/make-app.sh`. Code signing and notarization in Phase 6 will want
either that script extended or an Xcode project added on top of the same
sources. Adding one later costs nothing — the sources do not move.

---

## 2. The notch is measured, never assumed

**Decision.** `NotchGeometryResolver` derives the notch rect from
`NSScreen.safeAreaInsets.top` plus `auxiliaryTopLeftArea` and
`auxiliaryTopRightArea`:

```
notchWidth = screen.frame.width - auxLeft.width - auxRight.width
notchHeight = safeAreaInsets.top
```

**Why.** macOS exposes no "notch size" API. The auxiliary areas are the usable
menu bar strips either side of the cut-out, so the gap between them *is* the
notch. Values differ per model and per scaled resolution — a 16" MacBook Pro at
1800×1169 reports a 221×38pt notch, a 14" at 1512×982 reports roughly 160×38 —
so no constant would be correct.

A measured gap narrower than `minimumDetectableNotchWidth` (40pt) is treated as
rounding noise, not a notch.

**Note.** The notch is not exactly centred: that 16" reports 791pt on the left
and 788pt on the right. The island therefore centres on `anchorRect.midX`, not
on `screen.frame.midX`.

---

## 3. Geometry is pure; AppKit is a thin edge

**Decision.** `NSScreen` is converted to a `Sendable` `ScreenSnapshot` value at
the edge (`NSScreen+Snapshot.swift`). Every calculation after that point —
detection, display selection, panel framing — is a pure function in
`NexIslandCore`.

**Why.** `NSScreen` is a live, main-thread-bound object, which makes the maths
that depends on it untestable without hardware. With snapshots, every branch
(notched, notchless, external, negative-origin display, display narrower than
the island) is covered by unit tests that need no display at all. The 32 tests
in this repository run in 40ms.

**Cost.** One extra value type and a mapping function.

---

## 4. One layout function, two consumers

**Decision.** `PanelLayout.panelSize(for:geometry:metrics:)` is called both by
`NotchWindowController` (to set the `NSPanel` frame) and by `IslandViewModel`
(to set the SwiftUI card frame).

**Why.** The window and its content must agree on size to the point. Two
implementations would drift, and the symptom — content clipped or floating
inside its own window mid-animation — is miserable to debug.

---

## 5. Borderless, non-activating `NSPanel` above the menu bar

**Decision.**

```swift
styleMask       = [.borderless, .nonactivatingPanel]
level           = .statusBar + 2        // 27; menu bar is 24
collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
canBecomeKey    = isKeyEligible         // only while expanded
```

**Why each part.**

- **`.nonactivatingPanel`** — clicking the island must not pull focus away from
  whatever the user was doing, which the design guidelines require ("avoid
  blocking user interactions with other applications"). A non-activating panel
  can still take key focus for Escape and, in Phase 2, for typing a task.
- **Level 27** — the island has to draw over the menu bar row to occupy the
  notch. 27 is above the menu bar (24) but below system pop-up menus, so an
  open menu still covers the island, which is correct.
- **`.canJoinAllSpaces` + `.fullScreenAuxiliary`** — the island stays visible
  across Spaces and over full-screen apps.
- **`canBecomeKey` gated on state** — the compact bar must never swallow the
  keyboard; only the dashboard does.

**Cost.** Nothing may be drawn *inside* the notch cut-out, because that area is
hardware. The compact layout reserves it (`PanelLayout.reservedNotchWidth`) and
lays content out in the shoulders.

---

## 6. The window resizes in two steps; only the content animates

**Decision.** On expand, the panel frame jumps to its final size *before* the
content animates. On collapse, the content animates first and the frame shrinks
afterwards, gated by `IslandMetrics.collapseAnimationDuration` and a cancellable
`Task`.

**Why.** Animating an `NSWindow` frame every display refresh is visibly janky —
the window server and SwiftUI fight over the same 16ms. Animating SwiftUI
content inside a window that is already the right size is smooth. Because the
panel is transparent and the content is pinned to the top edge, the frame jump
is invisible.

**Invariant this depends on:** the island's **top edge never moves** between
states. `PanelLayoutTests.testExpandedGrowsDownwardFromTheSameTopEdge` guards it.

**Cost.** `collapseAnimationDuration` and `IslandAnimation.collapse` must stay
in step. If the spring is retuned, update both. During the ~0.34s collapse the
window is still expanded-sized, so clicks in that area are absorbed.

---

## 7. Collapse gestures without extra permissions

**Decision.**

- **Click outside** — `NSEvent.addGlobalMonitorForEvents` for mouse-down.
- **Escape** — `NSPanel.cancelOperation(_:)` plus a local `keyDown` monitor.

**Why.** Global *mouse* monitors need no entitlement. Global *keyboard* monitors
require Accessibility/Input Monitoring, which is a permission dialog this app
has no business asking for. The local monitor only sees events delivered to
NexIsland, which is enough because the panel takes key focus when expanded.

Global monitors only report events delivered to *other* applications, so a click
on the island itself never arrives there; the frame check in
`handleClickOutside()` is belt and braces.

---

## 8. Features plug in through `IslandModule`

**Decision.** `IslandModule` + `IslandModuleRegistry` in `NexIslandShell`. The
compact bar renders each module's optional accessory; the expanded grid renders
its content. Phase 1 registers nothing.

**Why.** It is the seam that keeps Todo from knowing about Pomodoro, and keeps
all of them from knowing about the notch, the panel, or each other. Shipping the
seam without the features is also why there are no feature placeholders in the
UI: the plan asks for working functionality over placeholder UI, so the expanded
dashboard shows real information — the live clock and the resolved display
geometry — and an honest empty state where modules will go.

---

## 9. The expanded view reports its own geometry

**Decision.** The dashboard footer shows the resolved display summary, e.g.
`Built-in Retina Display · 1800×1169 @2x · notch 221×38`.

**Why.** Notch detection is the one part of this app that cannot be fully
verified by unit tests — it depends on the machine it runs on. Putting the
measurement on screen turns "does detection work on a 14-inch?" into a glance.
Phase 4 can move it behind a debug toggle in settings.

---

## 10. Concurrency

Everything that touches AppKit or SwiftUI is `@MainActor`. Values that cross
boundaries (`ScreenSnapshot`, `NotchGeometry`, `IslandMetrics`, `IslandState`)
are `Sendable` structs and enums. `NSEvent` is explicitly non-`Sendable`, so the
local key monitor returns only a `Bool` decision out of
`MainActor.assumeIsolated` — never the event.

Built in Swift 6 language mode with no concurrency warnings.

---

## Open questions for later phases

- **Mini Activity mode** (plan §3.3) needs a producer. It should arrive with the
  first live activity — Pomodoro countdown or music playback — as a third
  `IslandState` plus a size in `PanelLayout`, not as an empty mode now.
- **Hover-to-peek** is not implemented. The compact bar only brightens its
  chevron on hover; opening still needs a click.
- **Per-display islands.** One island on one display today. Multiple displays
  are *handled* (geometry re-resolves, the island follows the chosen display),
  but if simultaneous islands are wanted, `NotchWindowController` becomes one
  instance per display and `ScreenSelection` becomes a filter.
- **Persistence** (`IslandMetrics`, theme, chosen display) is Phase 4's.
