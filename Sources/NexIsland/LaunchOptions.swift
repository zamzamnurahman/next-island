import Foundation

/// Command-line switches for automation: the smoke test, screenshots, and
/// opening straight to a tab while developing.
///
///     NexIsland --expanded --tab=pomodoro
///
/// Nothing here is persisted: `--tab` does not overwrite the user's last tab.
struct LaunchOptions: Equatable {
    var startsExpanded = false
    var tab: String?

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        for argument in arguments.dropFirst() {
            if argument == "--expanded" {
                startsExpanded = true
            } else if argument.hasPrefix("--tab=") {
                let value = String(argument.dropFirst("--tab=".count))
                tab = value.isEmpty ? nil : value
            }
        }
    }
}
