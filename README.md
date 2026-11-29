# NexIsland

> Your productivity, right at the notch.

A native macOS productivity companion that lives in the MacBook notch area.
This repository currently contains **Phase 1 — Project Foundation**: a working
floating notch interface, ready to receive productivity modules.

## Status

| Phase | Scope | State |
|---|---|---|
| 1 | Project foundation, notch detection, floating panel, compact/expanded modes | ✅ Done |
| 2 | Todo, Calendar, Pomodoro, persistence, notifications | Not started |
| 3 | Music integration (Apple Music, Spotify) | Not started |
| 4 | Settings, theming, shortcuts, launch at login | Not started |
| 5 | Weather, Notes, System Monitor, Clipboard, statistics | Not started |
| 6 | Testing, optimization, signing, notarization | Not started |

Music, Todo, Calendar and Pomodoro are deliberately **not** implemented — they
plug in through `IslandModule` (see "Adding a module" below).

## Requirements

- macOS 14 or later
- Swift 6 toolchain (Xcode 16 or later)

## Build and run

```bash
# Development: run straight from the terminal
swift run

# Or build a real .app bundle (LSUIElement, ad-hoc signed)
./scripts/make-app.sh release
open build/NexIsland.app

# Tests
swift test
```

Xcode users can open the package directly — `open Package.swift` — and build or
run the `NexIsland` scheme.

NexIsland runs as an accessory app: no Dock icon and no app menu. The menu bar
item is the entry point — **Open NexIsland**, **Re-detect Display**, and
**Quit NexIsland**.

## What Phase 1 does

- Detects every attached display and measures the physical notch from
  `NSScreen.safeAreaInsets` and the auxiliary menu bar areas either side of the
  cut-out.
- Picks the display to live on (prefers a notched one, then the built-in panel).
- Positions a borderless, non-activating `NSPanel` above the menu bar, centred
  on the **notch** rather than on the screen — the notch is not always exactly
  centred.
- **Compact mode:** a thin bar in the notch row showing the time, with the
  hardware notch reserved as dead space and content laid out in the shoulders
  either side.
- **Expanded mode:** the dashboard shell, which springs down out of the notch.
  It shows the live clock, the resolved display geometry, and the region
  modules will occupy.
- Collapses on Escape, on a click anywhere outside the island, and from the
  collapse button.
- Re-resolves geometry when displays are connected, disconnected or rearranged.
- **Fallback for Macs without a notch:** a rounded pill centred just below the
  menu bar, so the real menu bar stays clickable. Same features, same code path.

## Project layout

SwiftPM requires `Sources/<TargetName>/`, so the plan's proposed folder names
map onto targets. The boundaries are the same — and now enforced by the
compiler, since a target cannot see what it does not depend on.

```
Sources/
├── NexIslandCore/        → plan's Core/ (DesignSystem, Models, Utilities)
│   ├── Models/           IslandState, ScreenSnapshot, NotchGeometry,
│   │                     NotchGeometryResolver, PanelLayout, ScreenSelection
│   ├── DesignSystem/     IslandMetrics, IslandTheme, IslandAnimation
│   └── Utilities/        IslandLog
├── NexIslandNotch/       → plan's Core/NotchManager + Integrations
├── NexIslandShell/       → plan's Features/<shell> (SwiftUI only)
├── NexIslandWindow/      → plan's Core/WindowManager
└── NexIsland/            → plan's App/ (entry point + composition root)

Tests/                    → plan's Tests/
Resources/Info.plist      → bundle metadata used by scripts/make-app.sh
docs/ARCHITECTURE.md      → module boundaries and technical decisions
```

Dependency direction, which nothing may violate:

```
NexIsland (app)
 ├── NexIslandWindow ──► NexIslandNotch ──► NexIslandCore
 └── NexIslandShell  ───────────────────►  NexIslandCore
```

`NexIslandWindow` and `NexIslandShell` do not know about each other. The window
hosts any SwiftUI view; `AppCoordinator` is the only type that knows both.

## Adding a module (Phase 2 onward)

1. Add a target, e.g. `Sources/NexIslandTodo/`, depending on `NexIslandCore`
   (and `NexIslandShell` for the `IslandModule` protocol).
2. Conform a view model to `IslandModule`:

```swift
@MainActor
final class TodoModule: IslandModule {
    let id = "todo"
    let title = "Todo"
    let systemImage = "checklist"

    func compactAccessory() -> AnyView? { AnyView(TodoBadge(...)) }
    func expandedContent() -> AnyView { AnyView(TodoWidget(...)) }
}
```

3. Register it in `AppCoordinator`:

```swift
viewModel.modules.register(TodoModule(...))
```

The compact bar and the expanded grid pick it up with no further changes.

## Known constraints

- The compact bar overlaps the menu bar row for `compactShoulderWidth` points
  either side of the notch (92pt by default, so x 699–1104 on an 1800pt-wide
  display). That strip of the menu bar is usually empty, but the value is
  configurable in `IslandMetrics`.
- The panel sits below system pop-up menu level, so an open menu correctly
  draws over the island.
- `swift run` starts an unbundled binary. Features needing a bundle identifier
  and usage descriptions — notifications, EventKit — require
  `scripts/make-app.sh`, and Phase 2 should add the relevant keys to
  `Resources/Info.plist`.

See `docs/ARCHITECTURE.md` for why each of those choices was made.
