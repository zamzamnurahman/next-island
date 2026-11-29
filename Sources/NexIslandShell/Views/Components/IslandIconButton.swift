import NexIslandCore
import SwiftUI

/// Small circular control used in the expanded header.
struct IslandIconButton: View {
    let systemImage: String
    let help: String
    let theme: IslandTheme
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .frame(width: 22, height: 22)
                .background {
                    Circle().fill(Color.white.opacity(isHovering ? 0.16 : 0.08))
                }
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering in
            withAnimation(IslandAnimation.hover) { isHovering = hovering }
        }
    }
}
