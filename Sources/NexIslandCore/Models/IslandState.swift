import Foundation

/// The presentation states the island can be in.
///
/// Phase 1 ships `compact` and `expanded` only. `Mini Activity` mode from the
/// product plan arrives with the first live activity producer (Pomodoro / Music),
/// because a mode with nothing to report would be empty chrome.
public enum IslandState: String, CaseIterable, Sendable {
    /// Default resting state: a thin bar hugging the notch row.
    case compact
    /// The productivity dashboard, grown downward out of the notch.
    case expanded

    public var isExpanded: Bool { self == .expanded }

    public var toggled: IslandState {
        switch self {
        case .compact: .expanded
        case .expanded: .compact
        }
    }
}
