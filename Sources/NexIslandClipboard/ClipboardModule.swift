import NexIslandCore
import NexIslandShell
import SwiftUI

@MainActor
public final class ClipboardModule: IslandModule {
    public let id = "clipboard"
    public let title = "Clipboard"
    public let systemImage = "doc.on.clipboard"

    let viewModel: ClipboardViewModel

    public init(pasteboard: any PasteboardAccessing, preferences: any PreferencesStoring) {
        viewModel = ClipboardViewModel(pasteboard: pasteboard, preferences: preferences)
    }

    public func expandedContent() -> AnyView {
        AnyView(ClipboardWidgetView(viewModel: viewModel))
    }
}
