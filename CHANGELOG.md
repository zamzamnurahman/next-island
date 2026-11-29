# Changelog

All notable changes. Versions follow [Semantic Versioning](https://semver.org).

## 1.1.0 — 2026-11-30

### Added
- Open the island by resting the pointer on the notch; it closes when the
  pointer leaves, unless you have clicked inside. Never takes keyboard focus on
  hover. Toggle in Settings › Opening.

### Changed
- The compact bar no longer shows a clock. Live accessories sit either side of
  the notch.

### Fixed
- Macs without a notch now show module accessories in the compact pill.

## 1.0.0 — 2026-11-30

The first complete release: all six phases of the product plan.

### The island
- Floating panel over the MacBook notch, centred on the measured notch rather
  than the screen; a pill below the menu bar on Macs without one.
- Compact bar with up to two live accessories beside the notch; dashboard that
  springs down out of the notch.
- Collapses on Escape, a click outside, or the collapse button. Follows display
  changes.

### Modules
- **Today** — daily summary and a week of focus with streak and best day.
- **Tasks** — priority, due date, notes, categories; Today / Upcoming / All /
  Done; overdue work stays in Today.
- **Calendar** — agenda, month grid, countdown, quick event creation, one
  reminder for the next event; every permission state explained.
- **Focus** — Pomodoro that stores an end date, so it survives collapse,
  relaunch and sleep; daily statistics.
- **Music** — Apple Music and Spotify by listening to their broadcasts;
  artwork and controls once Automation is allowed.
- **Notes** — first-line titles, search, pins, autosave.
- **Weather** — Open-Meteo, no key, city search instead of location access.
- **System** — CPU, memory, network, battery; samples only while on screen.
- **Clipboard** — opt-in, memory-only history that skips password-manager clips.

### Customization
- Settings window: dark or system appearance, six accents, module order and
  visibility, global show/hide shortcut, alert preferences, launch at login.
- ⌘1–⌘9 switch tabs, ⌘, opens settings.

### Quality
- 326 tests: domain rules, stores, adapters, features against in-memory
  doubles, every SwiftUI body rendered, and performance budgets.
- Idle at 0.37% average CPU and 26 MB on a 16" MacBook Pro, with no leak
  growth (`scripts/measure-idle.sh`).
- `scripts/smoke-test.sh` launches the real bundle and checks the window on
  every tab.
- Hardened runtime with the two entitlements it needs; `scripts/release.sh`
  builds a universal, signed, notarized DMG given a Developer ID.

### Fixed during development
- The dashboard kept running at zero opacity while the island was closed
  (12–32% idle CPU). It is now built only while open.
