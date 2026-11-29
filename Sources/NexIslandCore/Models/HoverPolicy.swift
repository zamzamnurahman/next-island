import Foundation

/// When resting the pointer on the island should open it, and when moving
/// away should close it again.
///
/// Pure, so every rule below is unit tested; `NotchWindowController` only
/// runs the timers it asks for.
///
/// - Opening needs a short dwell, so a pointer *crossing* the notch on its way
///   to the menu bar does not open anything.
/// - An island opened by hover closes when the pointer leaves — after a grace
///   period, so a slightly overshot movement does not slam it shut.
/// - Once the user clicks or types inside, it no longer closes on leave: they
///   are using it, perhaps typing a task while the pointer drifts. It then
///   closes like a clicked-open island, with a click outside or Escape.
/// - After closing with the pointer still on the island, it does not reopen
///   until the pointer has left and come back.
public struct HoverPolicy: Equatable, Sendable {

    public enum Action: Equatable, Sendable {
        case none
        case scheduleExpand(after: TimeInterval)
        case scheduleCollapse(after: TimeInterval)
        case cancelPending
    }

    public var isEnabled: Bool
    public var openDelay: TimeInterval
    public var closeDelay: TimeInterval

    public private(set) var openedByHover = false
    public private(set) var engaged = false
    public private(set) var armed = true

    public init(isEnabled: Bool = true, openDelay: TimeInterval = 0.15, closeDelay: TimeInterval = 0.4) {
        self.isEnabled = isEnabled
        self.openDelay = openDelay
        self.closeDelay = closeDelay
    }

    public mutating func pointerEntered(state: IslandState) -> Action {
        guard isEnabled else { return .none }
        switch state {
        case .compact:
            return armed ? .scheduleExpand(after: openDelay) : .none
        case .expanded:
            // Came back before the grace period ran out.
            return .cancelPending
        }
    }

    public mutating func pointerExited(state: IslandState) -> Action {
        armed = true
        switch state {
        case .compact:
            // Left before the dwell finished: it was passing through.
            return .cancelPending
        case .expanded:
            guard isEnabled, openedByHover, !engaged else { return .none }
            return .scheduleCollapse(after: closeDelay)
        }
    }

    public mutating func didExpand(byHover: Bool) {
        openedByHover = byHover
        engaged = false
    }

    public mutating func userEngaged() {
        engaged = true
    }

    public mutating func didCollapse(pointerInside: Bool) {
        openedByHover = false
        engaged = false
        armed = !pointerInside
    }
}
