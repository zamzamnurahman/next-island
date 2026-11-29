import OSLog

/// Subsystem-scoped loggers. `os.Logger` is cheap and off by default, which
/// matters for an app that is always running in the background.
public enum IslandLog {
    private static let subsystem = "com.nexisland.NexIsland"

    public static let app = Logger(subsystem: subsystem, category: "app")
    public static let notch = Logger(subsystem: subsystem, category: "notch")
    public static let window = Logger(subsystem: subsystem, category: "window")
    public static let shell = Logger(subsystem: subsystem, category: "shell")
}
