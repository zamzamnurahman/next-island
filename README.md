# NexIsland

> Your productivity, right at the notch.

A native macOS productivity companion that lives in the MacBook notch area.
NexIsland 1.0 — all six phases of the plan: a floating notch interface with
nine modules — Today, Tasks, Calendar, Focus, Music, Notes,
Weather, System and Clipboard — local persistence, notifications and a settings
window.

## Status

| Phase | Scope | State |
|---|---|---|
| 1 | Project foundation, notch detection, floating panel, compact/expanded modes | ✅ Done |
| 2 | Todo, Calendar, Pomodoro, persistence, notifications, navigation | ✅ Done |
| 3 | Music integration (Apple Music, Spotify) | ✅ Done |
| 4 | Settings, theming, shortcuts, launch at login | ✅ Done |
| 5 | Weather, Notes, System Monitor, Clipboard, statistics | ✅ Done |
| 6 | Testing, optimization, signing, notarization | ✅ Done |

326 tests cover the domain rules, the stores, the adapters, the feature
modules, every SwiftUI body and performance budgets. At idle it uses about
0.4% CPU and 26 MB.

## Requirements

- macOS 14 or later
- Swift 6 toolchain (Xcode 16 or later)

## Build and run

```bash
# Build a real .app bundle (LSUIElement, ad-hoc signed) — recommended
./scripts/make-app.sh release
open build/NexIsland.app

# Quick development loop (see "Running unbundled" below)
swift run

# Tests
swift test
```

Xcode users can open the package directly — `open Package.swift` — and build or
run the `NexIsland` scheme.

NexIsland runs as an accessory app: no Dock icon and no app menu. The menu bar
item is the entry point — **Open NexIsland**, **Re-detect Display**,
**Settings…** and **Quit NexIsland**.

### Keyboard

| Shortcut | Where | Does |
|---|---|---|
| ⌥⌘I (configurable) | anywhere | Show or hide the island |
| ⌘1 – ⌘9 | open dashboard | Jump to a tab |
| ⌘, | open dashboard, menu bar item | Settings |
| Esc | open dashboard | Collapse |
| Space | Music tab | Play / pause |

The global shortcut uses Carbon's `RegisterEventHotKey`, which needs no
Accessibility or Input Monitoring permission.

### Checks

```bash
swift test                     # 326 unit, integration, rendering and performance tests
./scripts/smoke-test.sh        # launches the real bundle; checks the window on every tab
./scripts/measure-idle.sh 30   # fails above 1% average CPU, 80 MB, or growing leaks
```

### Releasing

```bash
# Local: universal, hardened runtime, ad-hoc signed DMG (runs on this Mac only)
./scripts/release.sh --skip-notarize

# Distribution: needs a "Developer ID Application" certificate and a
# notarytool profile (xcrun notarytool store-credentials …)
DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE=nexisland ./scripts/release.sh
```

The script runs the tests, builds an `arm64` + `x86_64` binary, signs with the
hardened runtime and `Resources/NexIsland.entitlements`, notarizes and staples
when given an identity, and writes `build/release/NexIsland-<version>.dmg`
with its SHA-256. CI (`.github/workflows/ci.yml`) builds, tests and runs the
ad-hoc pipeline on every push. `scripts/make-icon.swift` regenerates the icon.

Launch switches for automation: `--expanded` opens the dashboard at launch,
`--tab=<id>` picks a tab (`today`, `tasks`, `calendar`, `pomodoro`, `music`,
`notes`, `weather`, `system`, `clipboard`) without changing the saved one.

### Running unbundled

`swift run` produces a binary with no `Info.plist` and no bundle identifier.
Two system frameworks refuse to work in that state, and would *terminate the
process* rather than return an error, so both are guarded:

| Feature | `swift run` | `make-app.sh` bundle |
|---|---|---|
| Tasks, local persistence | works | works |
| Pomodoro timer | works | works |
| Calendar (EventKit) | reports "needs the bundled app" | works |
| Notifications | silently unavailable | works |

Use `swift run` for UI iteration; use the bundle to exercise Calendar and
notifications.

### Permissions

Every prompt is asked for at the moment it is first needed, never at launch:

- **Calendar** — the Calendar tab asks when you first open it. Full access is
  needed to read your agenda; add-only access still allows creating events, and
  the tab says so.
- **Notifications** — asked the first time an alert is actually armed (a
  Pomodoro started, or an event reminder).
- **Automation (Music, Spotify)** — asked the first time you press a playback
  control or **Connect** in the Music tab. Following what is playing needs no
  permission at all; only artwork, an exact position and the controls do.

There is no account and no backend. Everything you create stays on the Mac.
Only two features touch the network, and only when used:

- **Weather** sends the city you search for to Open-Meteo, then the chosen
  place's coordinates. No API key, no cookies.
- **Music** downloads Spotify's cover art from Spotify's image CDN, as Spotify
  itself does.

Clipboard history is opt-in, kept in memory only, never written to disk, and
skips anything a password manager marks as secret.

## What it does

### The island (Phase 1)

- Measures the physical notch from `NSScreen.safeAreaInsets` and the auxiliary
  menu bar areas flanking the cut-out; picks the display to live on.
- Positions a borderless, non-activating `NSPanel` above the menu bar, centred
  on the **notch** rather than on the screen — the notch is not always exactly
  centred.
- **Compact mode:** a thin bar in the notch row carrying up to two live module
  accessories — one either side of the notch, hugging it. No clock: the menu bar
  already has one. With nothing live, the bar is simply a wider notch.
- **Open by hover:** rest the pointer on the notch and the dashboard opens;
  move away and it closes. A pointer merely crossing the notch opens nothing,
  hovering never takes keyboard focus from the app you are in, and once you
  click inside, the dashboard stays open until you click outside or press Esc.
  Switchable in Settings; clicking still works either way.
- **Expanded mode:** the dashboard, which springs down out of the notch, with a
  tab per registered module.
- Collapses on Escape, on a click outside, and from the collapse button.
- Re-resolves geometry when displays are connected, disconnected or rearranged.
- **Fallback for Macs without a notch:** a rounded pill centred just below the
  menu bar, so the real menu bar stays clickable. Same features, same code path.

### Tasks (Phase 2)

Create, edit and delete tasks with a title, notes, priority, due date and
category. Today / Upcoming / All / Done filters with live counts, an inline
editor per task, and quick add with a priority and due-date picker. **Today
includes overdue work** — a task that slipped is still today's problem. The
compact bar shows a progress ring and the number of tasks left.

### Calendar (Phase 2)

Today's agenda, the next few days, a countdown to the next event, a month grid
with event markers, and quick event creation into your default calendar. One
reminder is armed for the next event. Every access state — not asked, denied,
add-only, unavailable — has its own explanation rather than an empty list.

### Focus (Phase 2)

A Pomodoro timer with focus, short break and long break phases, configurable
durations and cycle length, and optional auto-advance. Start, pause, resume,
reset and skip. Today's statistics: completed sessions, time focused, time on
breaks. The countdown shows in the compact bar while it runs.

**The timer is reliable by construction.** It stores the phase's *end date*, not
a remaining count, so the countdown stays correct while the island is collapsed,
across a relaunch, and across the Mac sleeping. A phase that ends while the app
is closed is recorded at its real end time on next launch. There is no repeating
timer anywhere: one `Task` sleeps until the phase is due, and a notification is
armed for the same moment.

### Music (Phase 3)

Follows Apple Music and Spotify: artwork, title, artist and album, a progress
bar, and previous / play-pause / next. When both are open, whichever is playing
wins, and between two playing apps the one you touched last. The compact bar
shows a tiny cover and a level meter while music plays.

It **listens** rather than polls. Both players broadcast a distributed
notification on every change, which carries the track and needs no permission;
AppleScript is used only for what the broadcast lacks, and only once you have
allowed it. NexIsland never launches a player that is not already running.

### Settings (Phase 4)

A standard macOS settings window, from the gear in the dashboard, the menu bar
item, or ⌘,. Changes apply as they are made.

- **Appearance:** dark (blends into the bezel) or match system, and six accents.
- **Dashboard:** show, hide and reorder modules. Hidden modules keep running and
  keep their data; the last visible module cannot be hidden.
- **Keyboard:** the global shortcut, from a list of presets that do not collide
  with standard macOS shortcuts. A combination another app already owns is
  reported rather than silently ignored.
- **Notifications:** Focus alerts and event reminders on or off, and how long
  before an event to be reminded.
- **Launch at login** through `SMAppService`, including the case where macOS
  wants the user to approve it in Login Items.

### Today, Notes, Weather, System, Clipboard (Phase 5)

- **Today** — the first tab. A daily summary (tasks done and open, overdue
  work, focus time, events left and the next one) and a week of focus as a
  bar chart, with a streak and the best day. It reads the Tasks, Focus and
  Calendar data through their ports and depends on none of those modules.
- **Notes** — quick notes whose first line is the title, with search, pins and
  autosave a moment after you stop typing. ⌘N for a new note. A note left
  empty is discarded rather than kept as a blank row.
- **Weather** — pick a city once; current conditions, the next hours and five
  days. Cached, so it shows instantly on launch; refreshed when the dashboard
  opens if older than 30 minutes, and once an hour for the compact bar.
- **System** — CPU with a history, memory as Activity Monitor counts it,
  network throughput and battery, straight from the kernel with no permission.
  It samples every two seconds **only while the tab is on screen**. A low,
  discharging battery appears in the compact bar.
- **Clipboard** — the last 30 text clips: click to copy again, pin to keep,
  search. Off until you turn it on.

With more than five modules the tab bar goes icon-only (titles on hover), and
⌘1–⌘9 still reach every tab.

## Project layout

SwiftPM requires `Sources/<TargetName>/`, so the plan's proposed folder names map
onto targets. The boundaries are the same — and now enforced by the compiler,
since a target cannot see what it does not depend on.

```
Sources/
├── NexIslandCore/          Domain + ports. No AppKit windows, no SwiftData,
│   ├── Models/             no EventKit, no features.
│   │   ├── (island)        IslandState, ScreenSnapshot, NotchGeometry,
│   │   │                   NotchGeometryResolver, PanelLayout, ScreenSelection
│   │   ├── Todo/           TodoTask, TodoQuery, TodoFilter, TodoProgress
│   │   ├── Pomodoro/       PomodoroEngine, PomodoroSession, configuration, stats
│   │   └── Calendar/       CalendarEvent, CalendarAgenda, CalendarAccess
│   ├── Services/           The ports: TodoTaskStoring, PomodoroSessionStoring,
│   │                       PreferencesStoring, IslandNotificationScheduling,
│   │                       CalendarEventProviding
│   ├── DesignSystem/       IslandMetrics, IslandTheme, IslandAnimation
│   └── Utilities/          IslandLog
│
├── NexIslandPersistence/   SwiftData + UserDefaults adapters
├── NexIslandNotifications/ UserNotifications adapter
├── NexIslandMusicBridge/   Apple Music + Spotify adapters
├── NexIslandWeatherService/ Open-Meteo adapter
├── NexIslandSystem/        Launch at login, global shortcut, kernel metrics, pasteboard
├── NexIslandNotch/         NSScreen → ScreenSnapshot
├── NexIslandShell/         Island chrome, IslandModule seam, shared components
├── NexIslandWindow/        The floating NSPanel
├── NexIslandTodo/          Tasks feature
├── NexIslandCalendar/      Calendar feature (EventKit adapter lives here)
├── NexIslandPomodoro/      Focus feature
├── NexIslandMusic/         Music feature
├── NexIslandSettings/      Settings window (Core only)
├── NexIslandInsights/      Today: daily summary + focus statistics
├── NexIslandNotes/         Notes feature
├── NexIslandWeather/       Weather feature
├── NexIslandSystemMonitor/ System feature
├── NexIslandClipboard/     Clipboard feature
└── NexIsland/              Entry point + composition root

Tests/
├── NexIslandCoreTests/        Pure domain rules
├── NexIslandNotchTests/       NSScreen mapping
├── NexIslandPersistenceTests/ Store round-trips, in-memory SwiftData
├── NexIslandMusicBridgeTests/ Player reply parsing, real AppleScript execution
├── NexIslandSystemTests/      Hot-key, launch-at-login, live kernel and pasteboard reads
├── NexIslandWeatherServiceTests/ Open-Meteo response parsing
└── NexIslandFeatureTests/     Feature modules against in-memory adapters,
                               plus SwiftUI body rendering

Resources/Info.plist        Bundle metadata and usage descriptions
docs/ARCHITECTURE.md        Module boundaries and technical decisions
```

Dependency direction, which nothing may violate:

```
                    NexIsland (app — the only place that knows every layer)
                          │
      ┌───────────────────┼────────────────────┬──────────────────┐
      │                   │                    │                  │
 NexIslandTodo   NexIslandCalendar   NexIslandPomodoro    NexIslandWindow
      │                   │                    │                  │
      └──────── NexIslandShell ────────────────┘          NexIslandNotch
                          │                                        │
                          └──────── NexIslandCore ◄────────────────┘
                                         ▲
                     NexIslandPersistence │ NexIslandNotifications
```

- Features depend on **Core** (domain + ports) and **Shell** (the module seam)
  and on nothing else — not on each other, and not on any infrastructure target.
  The app injects the adapters.
- `NexIslandWindow` and `NexIslandShell` do not know about each other. The
  window hosts any SwiftUI view.
- Nothing depends on a feature except the app.

## Adding a module

1. Add a target, e.g. `Sources/NexIslandWeather/`, depending on
   `NexIslandCore` and `NexIslandShell`.
2. If it needs something from outside — a service, a store — declare the
   **port** as a protocol in `NexIslandCore/Services/` and implement it in an
   infrastructure target. The feature never imports the adapter.
3. Conform a class to `IslandModule`:

```swift
@MainActor
public final class WeatherModule: IslandModule {
    public let id = "weather"
    public let title = "Weather"
    public let systemImage = "cloud.sun"
    public let compactAccessoryPriority = 1

    public func compactAccessory() -> AnyView? { AnyView(WeatherBadge(...)) }
    public func expandedContent() -> AnyView { AnyView(WeatherWidget(...)) }
}
```

4. Register it in `AppCoordinator.registerModules()`.

The dashboard grows a tab and the compact bar picks up the accessory, with no
change to the shell, the window layer or any other module. Read the island's
colours with `@Environment(\.islandTheme)` and reach for `IslandChip`,
`IslandTag`, `IslandCard`, `IslandSectionHeader`, `IslandEmptyState` and
`IslandErrorBanner` from the shell rather than restyling from scratch.

## Known constraints

- The compact bar overlaps the menu bar row for `compactShoulderWidth` points
  either side of the notch (116pt by default, so x 675–1128 on an 1800pt-wide
  display). That strip is usually empty, but the value is configurable in
  `IslandMetrics`.
- The panel sits below system pop-up menu level, so an open menu correctly draws
  over the island.
- The compact bar shows at most two module accessories; `compactAccessoryPriority`
  decides which. A running Pomodoro outranks everything.
- Only one reminder is armed for the calendar — the next event. The system
  Calendar already owns per-event alerts.
- One island on one display. Multiple displays are handled (geometry
  re-resolves, the island follows the chosen display) but there is no island per
  screen.

See `docs/ARCHITECTURE.md` for why each of those choices was made.
