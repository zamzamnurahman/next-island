import Foundation

public enum PasteboardRead: Equatable, Sendable {
    case text(String)
    /// Marked by its source as a password or one-time secret.
    case concealed
    /// Something other than text.
    case unsupported
}

@MainActor
public protocol PasteboardAccessing: AnyObject {
    /// Increments whenever anything is copied. Reading it is a single integer
    /// fetch, which is what makes watching the clipboard affordable.
    var changeCount: Int { get }
    func read() -> PasteboardRead
    func write(_ text: String)
}
