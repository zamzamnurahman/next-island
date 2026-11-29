import SwiftUI

/// Shared motion curves, so expansion, collapse and content changes feel like
/// one system rather than three separate animations.
public enum IslandAnimation {

    /// Opening the dashboard: a little overshoot, reads as "growing out of" the notch.
    public static let expand = Animation.spring(response: 0.40, dampingFraction: 0.76, blendDuration: 0.2)

    /// Closing: quicker and flatter. Paired with
    /// `IslandMetrics.collapseAnimationDuration`, which gates the window resize.
    public static let collapse = Animation.spring(response: 0.30, dampingFraction: 0.88, blendDuration: 0.1)

    /// Cross-fading content inside the island.
    public static let content = Animation.easeOut(duration: 0.18)

    /// Hover affordances.
    public static let hover = Animation.easeOut(duration: 0.14)

    public static func transition(to state: IslandState) -> Animation {
        state.isExpanded ? expand : collapse
    }
}
