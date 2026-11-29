import NexIslandCore
import SwiftUI

/// Uppercase section label.
public struct IslandSectionHeader: View {

    @Environment(\.islandTheme) private var theme
    private let title: String
    private let trailingText: String?

    public init(_ title: String, trailingText: String? = nil) {
        self.title = title
        self.trailingText = trailingText
    }

    public var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .textCase(.uppercase)
                .kerning(0.6)
            Spacer(minLength: 4)
            if let trailingText {
                Text(trailingText)
                    .monospacedDigit()
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(theme.textSecondary)
    }
}

/// Rounded surface for a block of widget content.
public struct IslandCard<Content: View>: View {

    @Environment(\.islandTheme) private var theme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            }
    }
}

/// What a module shows when it has nothing to show.
///
/// Phase 2 has several of these — no tasks today, no events, calendar access
/// not granted — and an empty state that explains itself is the difference
/// between "working" and "broken" from the user's side.
public struct IslandEmptyState: View {

    @Environment(\.islandTheme) private var theme

    private let systemImage: String
    private let title: String
    private let message: String?
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(
        systemImage: String,
        title: String,
        message: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(theme.textSecondary)

            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.textPrimary)

            if let message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                IslandChip(title: actionTitle, isSelected: true, action: action)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }
}

/// Inline, dismissible failure banner.
public struct IslandErrorBanner: View {

    @Environment(\.islandTheme) private var theme
    private let message: String
    private let onDismiss: () -> Void

    public init(message: String, onDismiss: @escaping () -> Void) {
        self.message = message
        self.onDismiss = onDismiss
    }

    public var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
            Text(message)
                .font(.system(size: 11))
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color.orange)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.orange.opacity(0.14))
        }
    }
}
