# NexIsland — Architecture and Technical Decisions

Forty-one decisions across six phases and what followed. Each has a cost; the cost is written
down so a later change can reverse it deliberately rather than by accident.

---

# Phase 1 — Project Foundation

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

# Phase 2 — Productivity Core

---

## 11. Ports in the domain, adapters at the edges

**Decision.** Every external capability a feature needs is declared as a
protocol in `NexIslandCore/Services/` — `TodoTaskStoring`,
`PomodoroSessionStoring`, `PreferencesStoring`, `IslandNotificationScheduling`,
`CalendarEventProviding` — and implemented in a separate infrastructure target.
Feature targets depend on `NexIslandCore` and `NexIslandShell` and **nothing
else**; `AppCoordinator` injects the adapters.

**Why.** The plan asks for "protocol-based service abstraction" and features
that are independently maintainable. Doing it this way makes that structural
rather than aspirational:

- `NexIslandTodo` cannot import SwiftData, because it does not depend on the
  target that does. The compiler enforces the boundary.
- Each feature is testable against an in-memory double, which is why
  `NexIslandFeatureTests` runs the real view models with no database, no
  EventKit and no notification centre.
- Swapping SwiftData for SQLite later touches one target.

**Cost.** One protocol and one mapping per capability. The adapters are small
enough that this is cheap; if a port ever grows more than a handful of methods
it is a sign the feature is reaching for too much.

---

## 12. Value types cross the boundary, never persistence objects

**Decision.** `TodoTask` and `CompletedPomodoroSession` are `Sendable` structs in
the domain. `TodoTaskRecord` and `PomodoroSessionRecord` are `@Model` classes
that exist only inside `NexIslandPersistence`, which maps between them.

**Why.** Same reasoning as `ScreenSnapshot` in Phase 1. A `@Model` object is a
live, context-bound reference: handing one to a view couples the UI to the
store's lifecycle, and makes every rule that touches a task require a database
to test. With value types, `TodoQuery` is pure and 25 tests cover it in two
milliseconds.

It also contains schema drift. An unknown stored priority degrades to `medium`
and an unknown stored phase is skipped, so a store written by a *newer* build
cannot crash an older one — both behaviours are tested.

**Cost.** A mapping function in each direction, and `save` does a fetch-then-
update rather than mutating an object the UI already holds.

---

## 13. The Pomodoro timer stores an end date, not a countdown

**Decision.** `PomodoroRunState.running(endsAt: Date)`. The remaining time is
`endsAt - now`, recomputed on every read. Pausing converts to
`paused(remaining:)`; resuming converts back using the *current* time.

**Why.** Everything the plan asks of this timer follows from it:

| Requirement | Why this satisfies it |
|---|---|
| "Timer must continue when the UI is collapsed" | There is nothing to keep running. |
| "Must handle application lifecycle changes" | The state is `Codable` and stored in preferences. |
| "Use reliable date-based countdown calculations" | Literally this. |
| "Avoid relying exclusively on repeating UI timers" | There is no repeating timer at all. |

A decrementing counter loses time whenever its ticks are throttled — a
collapsed window, a backgrounded app, a sleeping Mac. Those are not edge cases
for an app that lives in the menu bar all day; they are the normal condition.

**Consequences.** One `Task` sleeps until the end date and nothing else is
scheduled; it is cancelled on pause. `Task.sleep` uses a continuous clock, so it
survives system sleep. A `UNTimeIntervalNotificationTrigger` is armed for the
same instant as a user-facing backstop. And a phase that ended while the app was
closed is completed on next launch **at its real end date**, so last night's
focus does not land in today's statistics.

---

## 14. One calendar query per refresh

**Decision.** `CalendarViewModel.refresh()` makes a single EventKit query
spanning today, the next three weeks and the whole visible month, then derives
the agenda, the upcoming list, the countdown and the month markers from it with
pure functions in `CalendarAgenda`.

**Why.** `EKEventStore.events(matching:)` is synchronous and not cheap. Four
queries for four lists would make every calendar-change notification four times
as expensive, and the lists could disagree with each other. One query means the
module can afford to refresh on every change, which is what keeps it accurate.

---

## 15. EventKit and UserNotifications are guarded, not assumed

**Decision.** `EventKitCalendarProvider.isAvailable` and
`UserNotificationScheduler.isAvailable` check for a bundle identifier and, for
calendar, the usage description keys. When false, the feature reports why
instead of calling the framework.

**Why.** Both frameworks *terminate the process* rather than return an error
when used from a binary without the right `Info.plist` — and `swift run`
produces exactly such a binary. Without the guard, the development loop the
project will be built in would crash the first time the Calendar tab was opened.
The guard turns a crash into a sentence the user can act on.

**Cost.** Two availability checks, and a development mode where two features are
explicitly unavailable. `README.md` states which.

---

## 16. The notification port is synchronous

**Decision.** `IslandNotificationScheduling.schedule(_:)` is not `async`. The
adapter starts whatever `Task` it needs internally.

**Why.** An `async` port forced every caller into `Task { await … }`, which
meant the feature could not say when the alert had been armed — and made its
tests non-deterministic for no benefit, since nothing waits on a notification
anyway. Moving the asynchrony into the adapter made the features simpler *and*
the tests exact: `testStartingArmsOneCompletionAlertForTheRightMoment` asserts
the fire date directly.

**Cost.** Delivery is best-effort and failures are logged rather than returned.
That is the right trade for an alert.

---

## 17. Permission is asked at the moment of need

**Decision.** Calendar access is requested when the Calendar tab is first
opened. Notification authorization is requested the first time an alert is
actually armed. Neither is requested at launch.

**Why.** A permission prompt that appears the instant an app opens, before it
has shown the user anything, is the fastest way to get denied — and a denial is
much harder to reverse than a delay. By the time NexIsland asks, the user has
opened the thing that needs it.

At launch the scheduler only *reads* the current setting, which prompts nothing.

---

## 18. Access state is UI, not an error

**Decision.** `CalendarAccess` has a case for every outcome — `notDetermined`,
`denied`, `restricted`, `writeOnly`, `fullAccess`, `unavailable(reason:)` — and
`CalendarWidgetView` renders a different explanation for each.

**Why.** "My calendar is empty" and "NexIsland cannot see my calendar" look
identical in a list and are completely different problems. `writeOnly` in
particular is a state macOS 14 introduced and most apps get wrong: NexIsland can
still *create* events with it, so the composer stays available and the agenda
explains what is missing.

The plan asks for clear permission states and graceful handling of denied
permissions; this is what that looks like in practice. All five states are
rendered in the test suite.

---

## 19. The compact bar is a priority queue, not a third mode

**Decision.** `IslandModule.compactAccessoryPriority` orders accessories, the
bar shows at most two, and a module returns `nil` when it has nothing worth
reporting. Pomodoro claims 10, Tasks 5, Calendar 3 — and Calendar only within
three hours of an event.

**Why.** The plan's Mini Activity mode exists so a running timer is visible
without opening the dashboard. That requirement is met by the compact bar
carrying accessories, which needs no new state, no new size in `PanelLayout`
and no new animation path. The shoulders beside the notch are about 116pt each;
two accessories is what actually fits, so the limit is a measurement rather
than a preference.

A dedicated `miniActivity` state is still the right answer for a *different*
job — a transient, larger "now playing" style pill — and Phase 3 is where that
decision belongs, with music as a second live activity to design against.

---

## 20. A broken store costs history, not the app

**Decision.** `AppCoordinator.openDataStack()` tries the store on disk and, if
that fails, falls back to an in-memory container and logs it.

**Why.** The plan requires recovering gracefully from errors. A corrupt store
file should not leave the user with an app that will not launch — it should
leave them with an island that works and no task history. The only
unrecoverable case is SwiftData failing to create an in-memory container, which
means the framework itself is unusable.

---

## 21. SwiftUI bodies are tested by rendering them

**Decision.** `DashboardRenderingTests` mounts every surface — both island
states, all three modules, every calendar access state, every Pomodoro phase,
every task filter, the inline editor, the error banners — through
`ImageRenderer` and asserts output.

**Why.** No amount of domain testing catches a crash inside a `body`: a
duplicate `ForEach` identity, a force-unwrap, a binding into a stale value. 14
rendering tests catch those in a second.

`ImageRenderer` rather than a hosted `NSWindow`: hosting a window in the test
process crashed with a segmentation fault, and `ImageRenderer` needs no window
server session and leaves nothing behind between tests.

---

# Phase 3 — Music

---

## 22. Listen to the players; script them only when allowed

**Decision.** `ScriptingMusicProvider` has two channels. *Passive*: each
player's distributed notification (`com.apple.Music.playerInfo`,
`com.spotify.client.PlaybackStateChanged`) is parsed into `NowPlaying`.
*Active*: AppleScript, for artwork, an exact position and the controls.

The active channel runs only when Automation permission is already granted —
checked with `AEDeterminePermissionToAutomateTarget(…, askUserIfNeeded: false)`,
which never prompts — or when the user does something that needs it: presses a
control, or **Connect**.

**Why.** The plan asks to avoid excessive polling, and the broadcasts make
polling unnecessary: they arrive on every play, pause and track change, and
need no permission. That also means the island follows music from the moment it
launches without asking for anything — consistent with decision 17. Prompting
for Automation at launch, just because Music happened to be open, would be the
worst-timed prompt in the app.

**Cost.** Apple Music's broadcast carries no position, so it is *estimated*: a
resumed track continues from where the last reading left it, a new track starts
at zero. A seek inside Music is not broadcast, so the bar can drift until the
next reading; with permission granted, every broadcast triggers one, and opening
the dashboard always does.

---

## 23. Apple Events run off the main thread, and never launch a player

**Decision.** `AppleScriptRunner` owns one serial queue. Every script runs there
and its reply is converted into the `Sendable` `AppleScriptValue` before leaving
it. Before any script, the provider checks that the player is running.

**Why.** `NSAppleScript` blocks until the target app replies — and the first
time, until the user answers the consent prompt. On the main actor that would
freeze the island for as long as the prompt stays up. One serial queue also
keeps `NSAppleScript` on a single thread, which it expects.

The running check matters more than it looks: `tell application "Spotify"` to
an app that is not running **launches it**. A status read must never do that.

The scripts address players by bundle identifier (`application id "…"`) rather
than by name, so a renamed or localised app still resolves, and both status
scripts reply with the same list shape so one parser serves both.

---

## 24. Identities are normalised across channels

**Decision.** Apple Music broadcasts a track's persistent ID as a signed 64-bit
integer; AppleScript reports the same ID as 16 hex digits. The parser converts
the broadcast form into the AppleScript form.

**Why.** Without it, a broadcast and a scripted reading of the *same* track
disagree on its identity: artwork would be re-fetched on every pause, and a
resumed track would restart its progress bar at zero. Both are tested.

---

# Phase 4 — Customization

---

## 25. Settings gate behaviour from the outside

**Decision.** Features know nothing about settings. Turning an alert category
off wraps the system scheduler in `GatedNotificationScheduler`, which asks
`IslandSettings.allowsNotification(id:)` and cancels instead of scheduling.
Module visibility and order live in `IslandViewModel`; theme travels through
the existing `\.islandTheme` environment.

**Why.** Every feature would otherwise need a settings dependency, and each new
setting would touch several targets. As built, adding Phase 4 changed one line
in the Pomodoro and Calendar view models — the notification identifiers moved
into `IslandNotificationID` so the gate can categorise them.

---

## 26. Settings decode field by field

**Decision.** `IslandSettings.init(from:)` decodes every field independently
with its own default.

**Why.** Synthesised `Codable` fails the *whole* value if one field is missing
or unrecognised, so a settings blob from an older build — or one with a new
accent added later — would silently reset every preference. Tested both ways.

---

## 27. A global shortcut without a permission prompt

**Decision.** `CarbonHotKeyRegistrar` uses `RegisterEventHotKey`, and offers a
list of presets rather than a key recorder.

**Why.** It is the one global-shortcut API that needs neither Accessibility nor
Input Monitoring: the system delivers only the registered combination instead
of letting the app see the keyboard. An `NSEvent` global key monitor would
require exactly the prompt NexIsland avoids everywhere else.

Presets rather than a recorder: each one is known not to collide with a
standard macOS shortcut, and needs no modifier-less validation. If another app
already owns one, registration fails and the settings window says so.

**Cost.** A C callback cannot capture, so the registrar passes itself as
unretained user data. That is safe because the coordinator owns it for the life
of the app.

---

## 28. Dark means dark controls

**Decision.** On the dark surface `IslandRootView` forces `colorScheme = .dark`.
Hard-coded white fills became `theme.fill(_:)`, which follows the system on the
adaptive surface.

**Why.** A system in light mode would otherwise draw menus, date pickers and
toggles light on a black island. The adaptive surface made the opposite bug
visible: translucent white fills disappear on a light background.

---

# Phase 5 — Advanced Features

---

## 29. The dashboard exists only while it is open

**Decision.** `IslandRootView` inserts `ExpandedIslandView` when the island
expands and removes it when it collapses, with an opacity transition.

**Why.** It used to be kept in the tree at zero opacity, so the selected tab
went on running with the island closed — the live clock ticking every second,
the System tab sampling, Pomodoro and Music timelines, every animation inside.
Phase 1 to 4 content was quiet enough to hide it; Phase 5 was not. Measured on
the user's MacBook: **12–32% CPU and ~60 MB at idle before, 0.0–0.4% and 16 MB
after.** `CollapsedIslandIdleTests` keeps it that way by asserting no module's
dashboard is built while the island is compact.

**Cost.** The collapse is now a cross-fade *out* rather than a cross-fade
between two live layers. It reads the same at this speed.

**Lesson worth keeping.** Decision 6 justified the two-step window resize on
smoothness; it never asked what the hidden layer *cost*. "Nothing runs unless
someone is looking" now applies to the views, not just to the timers.

---

## 30. Small feature state goes through one generic port

**Decision.** `PreferencesStoring` gained
`codableValue(_:forKey:)` / `setCodableValue(_:forKey:)`, namespaced by feature
(`weather.location`, `clipboard.enabled`). Real data with identity — notes —
still gets its own port and SwiftData entity.

**Why.** Each new scalar would otherwise widen the protocol and every double of
it. The line is: if it has an identity and grows, it is a store; if it is a
setting, it is a key.

---

## 31. Today aggregates through ports, not through features

**Decision.** `InsightsModule` is built with `TodoTaskStoring`,
`PomodoroSessionStoring` and `CalendarEventProviding` — the same adapters the
Tasks, Focus and Calendar modules receive — and computes `DailySummary` and
`FocusWeek` with pure functions in Core.

**Why.** A summary is exactly the feature that tempts one module to import
three others. Going through the ports keeps the "no feature depends on another"
rule intact, and the summary is as testable as everything else. Missing
calendar access shows as *absent*, not as zero events.

---

## 32. Weather without a key

**Decision.** Open-Meteo, `timeformat=unixtime`, a city search instead of
CoreLocation, and a cached last report.

**Why.** No API key means nothing secret in the binary and nothing for the user
to sign up for. A typed city instead of location services means no location
permission and nothing more precise than a town leaves the Mac. Unix times
avoid parsing local-time strings; `utc_offset_seconds` gives the place's clock.
The cache means a report on screen at launch, before the network has woken up.
Search is debounced at 350 ms: one request per burst of typing.

---

## 33. Clipboard history is opt-in, in memory, and polls one integer

**Decision.** Off by default. In memory only. Clips carrying the
nspasteboard.org `Concealed`, `Transient` or `AutoGenerated` markers are counted
and dropped, never stored. While on, it reads `NSPasteboard.changeCount` once a
second.

**Why.** Clipboard contents are some of the most sensitive data on a Mac. A
history that starts recording because an app was installed, or that survives a
reboot on disk, is not one to ship. macOS posts no clipboard-change
notification, so polling is unavoidable; reading an integer once a second is
the cheapest form of it, and it only runs while the user has asked for it.

---

## 34. System metrics sample only while watched

**Decision.** The System tab drives sampling from its own `.task`, which SwiftUI
cancels when the tab leaves the screen. CPU and network are computed from two
samples by a pure calculator; a counter that goes backwards — a 32-bit
interface counter wrapping, an interface disappearing — reads as zero, not as a
spike.

**Why.** A monitor that costs CPU to tell you about CPU is a bad joke. With
decision 29, the tab costs nothing unless the island is open *and* on that tab.

---

# Phase 6 — Testing and Release

---

## 35. Idle cost is a test, not an impression

**Decision.** `scripts/measure-idle.sh` launches the bundle, waits 15 s for
launch work to finish, samples CPU with `top` for a window, and fails above
1% average CPU, 80 MB, or *any growth* in leaked memory while idle.

**Why.** Decision 29 was found by measuring, after five phases of assuming. A
number that can fail a release is the only kind that stays true. Current
result on a 16" MacBook Pro: **0.37% average, 0.8% peak, 26 MB, leaks flat.**

Two traps the script now avoids, both hit while writing it:

- A 5 s settle let startup leak into the average (5.2% instead of 0.4%).
- `leaks` reports ~288 nodes / 18 KB in *every* AppKit app on macOS 26 — three
  `NSXPCConnection` retain cycles created by Apple's AppIntents framework at
  launch, traced with `MallocStackLogging`. Failing on an absolute count would
  fail on the OS. Failing on growth catches ours.

---

## 36. Budgets, not baselines, for performance tests

**Decision.** `PerformanceTests` run each hot path at well past real-world size
— 5,000 tasks, 2,000 events, a year of sessions, 10,000 clipboard copies — and
assert an explicit time budget about 10× the measured time.

**Why.** XCTest `measure` blocks need a stored per-machine baseline to fail,
which SwiftPM does not keep. A generous budget catches the regression that
matters — an accidental quadratic — without flaking on a slow CI runner.

---

## 37. The real app is smoke-tested, not UI-tested

**Decision.** `scripts/smoke-test.sh` launches the actual bundle with
`--expanded --tab=…` for every module and checks the window server's view of
it: level above the menu bar, flush with the top, compact and dashboard sizes,
and that the process is still alive.

**Why.** XCUITest needs an Xcode project and an Accessibility-enabled runner;
the rendering tests already evaluate every SwiftUI body. What neither covers is
the AppKit edge — the panel, its level, its frame on real hardware — and that
is exactly what the window list reports, with no permission needed.

---

## 38. Hardened runtime, not App Sandbox

**Decision.** Developer ID distribution with the hardened runtime and two
entitlements: `automation.apple-events` and `personal-information.calendars`.
No sandbox.

**Why.** The sandbox would need temporary Apple Event exceptions for Music and
Spotify, which Apple does not grant to Developer ID apps outside the Mac App
Store review process, and NexIsland's floating panel, global hot key and
kernel metrics all sit uneasily inside it. The hardened runtime is what
notarization requires, and it blocks Apple Events and calendar access unless
entitled — so the entitlements file is the complete list of what the app is
allowed to reach.

**Cost.** Not Mac App Store distributable as is. A store build would be a
separate target with the sandbox, the Music feature reduced to the broadcast
channel, and the Clipboard and System modules reviewed against store rules.

---

## 39. One script from source to DMG

**Decision.** `scripts/release.sh` tests, builds universal, assembles, stamps
the build number from the commit count, signs, verifies, notarizes and staples
when given an identity, and packages a DMG with an Applications link and a
checksum. Without an identity it produces an ad-hoc build and says Gatekeeper
will block it elsewhere.

**Why.** Every manual release step is a step that eventually gets skipped. The
same script runs in CI in ad-hoc mode, so the pipeline is exercised on every
push even though only a machine with the certificate can produce a shippable
build.

---

# After 1.0

---

## 40. Hover opens, leaving closes, using keeps it

**Decision.** An `NSTrackingArea` with `.activeAlways` on the panel feeds a pure
`HoverPolicy`: a 150 ms dwell before opening, a 400 ms grace before closing,
no close-on-leave once the user has clicked or typed inside, and no reopening
until a pointer that was on the island when it closed has left. A hover-opened
island is ordered front but **not** made key and never activates the app.

**Why.** Each rule answers a specific failure. Without the dwell, every trip to
the menu bar's centre opens the island. Without the grace, overshooting the
dashboard's edge slams it shut. Without engagement, a user typing a task while
the pointer drifts loses their dashboard. Without re-arming, pressing Esc with
the pointer still on the notch reopens it immediately. And a hover that stole
keyboard focus would break typing in whatever app the user was really in —
verified on the user's Mac: the frontmost app is unchanged while the island is
hover-open.

`.activeAlways` matters: NexIsland is an accessory app and is essentially never
active, and the default tracking options only report while it is.

**Cost.** Escape does nothing on an island opened by hover and not yet clicked,
because it does not hold the keyboard — moving the pointer away closes it
instead. That is the trade for never stealing focus.

**Verified** on hardware with the cursor warped through each case: crossing
(stays closed), resting (opens to 700×360), moving inside (stays open), leaving
(closes). Synthetic `CGEvent` mouse moves were not usable for this — they need
Accessibility permission and are silently dropped without it.

---

## 41. The compact bar has no clock

**Decision.** Removed at the user's request. Accessories now sit one either
side of the notch, toward it; the no-notch pill now shows accessories too,
which it never did before.

---

## Open questions after 1.0

- **Mini Activity mode** (plan §3.3). With music as a second live activity
  the compact accessories still carry it: a running Pomodoro and playing music
  fit side by side in the shoulders. A larger transient pill (track change
  announcements, say) would be the reason to add a third `IslandState`; nothing
  in the plan needs one yet.
- **Seeking and volume.** Neither is in the plan's feature list. Both are one
  AppleScript command each when wanted.
- **Per-display islands.** One island on one display today. Multiple displays
  are *handled* (geometry re-resolves, the island follows the chosen display),
  but if simultaneous islands are wanted, `NotchWindowController` becomes one
  instance per display and `ScreenSelection` becomes a filter.
- **Keyboard focus on expand.** The panel is non-activating, so clicking the
  island gives it key focus without disturbing the foreground app — which is
  what the design guidelines ask for. If the panel fails to become key, the
  window controller falls back to activating the app so the dashboard can still
  be typed into. `IslandMetrics.activatesAppOnExpand` forces that behaviour on
  if the fallback ever proves unreliable.
- **Task search and bulk editing.** The list is a day's work, not an inbox. If
  task counts grow past a screenful, filtering by category and a search field
  are the next things it needs.
- **Geometry settings.** Theme, layout, shortcut and alerts are user settings
  now; `IslandMetrics` (dashboard size, shoulder width) and the choice of
  display are still code-level defaults. They are the next candidates if users
  ask.
- **Recurring-event identity.** Each occurrence of a repeating event is
  identified by `eventIdentifier` plus its start date, which is enough for list
  identity but not for editing a single occurrence. Editing events is not in
  scope yet.
- **Statistics beyond a week.** The Today tab charts seven days; the store
  query takes any range, so a month view is UI work only.
- **Developer Mode and Quick Launcher** (plan §5, low priority) are not built.
  Both are new modules on the existing seam; Developer Mode would need a port
  for reading a repository's branch.
