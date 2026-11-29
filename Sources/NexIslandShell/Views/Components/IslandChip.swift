import NexIslandCore
import SwiftUI

/// Small pill control: a filter, a segment, a quick action.
///
/// Lives in the shell rather than in a feature so Tasks, Calendar and Pomodoro
/// cannot drift into three slightly different chips.
public struct IslandChip: View {

    @Environment(\.islandTheme) private var theme
    @State private var isHovering = false

    private let title: String
    private let systemImage: String?
    private let badge: Int?
    private let isSelected: Bool
    private let action: () -> Void

    public init(
        title: String,
        systemImage: String? = nil,
        badge: Int? = nil,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.badge = badge
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 9, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                if let badge, badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 9, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.14 : (isHovering ? 0.07 : 0)))
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(IslandAnimation.hover) { isHovering = hovering }
        }
    }
}

/// Non-interactive label: a due date, a calendar name, a category.
public struct IslandTag: View {

    @Environment(\.islandTheme) private var theme

    private let title: String
    private let systemImage: String?
    private let tint: Color?

    public init(title: String, systemImage: String? = nil, tint: Color? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 8, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(tint ?? theme.textSecondary)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill((tint ?? theme.textSecondary).opacity(0.12))
        }
    }
}
