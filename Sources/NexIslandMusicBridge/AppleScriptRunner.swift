import CoreServices
import NexIslandCore
import Foundation

/// A `Sendable` mirror of an AppleScript reply.
///
/// `NSAppleEventDescriptor` is neither `Sendable` nor safe to share across
/// threads, so replies are converted into this on the queue that produced them
/// and only plain values ever leave it.
public enum AppleScriptValue: Equatable, Sendable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case data(Data)
    case list([AppleScriptValue])
    case none

    public var stringValue: String? {
        switch self {
        case .string(let value): value
        case .number(let value): String(value)
        default: nil
        }
    }

    public var doubleValue: Double? {
        switch self {
        case .number(let value): value
        case .string(let value): Double(value.replacingOccurrences(of: ",", with: "."))
        default: nil
        }
    }
}

public enum AppleScriptOutcome: Equatable, Sendable {
    case success(AppleScriptValue)
    case failure(code: Int, message: String)

    /// `errAEEventNotPermitted`: the user declined Automation access.
    public var isPermissionDenied: Bool {
        if case .failure(let code, _) = self { return code == -1743 }
        return false
    }

    /// `procNotFound` / `connectionInvalid`: the app went away mid-call.
    public var isAppUnavailable: Bool {
        if case .failure(let code, _) = self { return code == -600 || code == -609 }
        return false
    }
}

/// Runs AppleScript off the main thread.
///
/// `NSAppleScript` blocks until the target app replies — and, the first time,
/// until the user answers the Automation prompt. Doing that on the main actor
/// would freeze the island, so every script runs on one serial queue, which also
/// keeps `NSAppleScript` on a single thread as it expects.
public final class AppleScriptRunner: Sendable {

    private let queue = DispatchQueue(label: "com.nexisland.applescript", qos: .userInitiated)

    public init() {}

    public func run(_ source: String) async -> AppleScriptOutcome {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let script = NSAppleScript(source: source) else {
                    continuation.resume(returning: .failure(code: -1, message: "Script did not compile"))
                    return
                }

                var errorInfo: NSDictionary?
                let reply = script.executeAndReturnError(&errorInfo)

                if let errorInfo {
                    let code = (errorInfo[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? -1
                    let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "AppleScript error \(code)"
                    continuation.resume(returning: .failure(code: code, message: message))
                    return
                }

                continuation.resume(returning: .success(Self.convert(reply)))
            }
        }
    }

    /// Asks whether Apple Events to `bundleIdentifier` are allowed, without
    /// ever showing the consent prompt.
    public func automationPermission(for bundleIdentifier: String) async -> AutomationPermission {
        await withCheckedContinuation { continuation in
            queue.async {
                let target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
                guard let address = target.aeDesc else {
                    continuation.resume(returning: .unknown)
                    return
                }

                let wildcard = AEEventClass(Self.fourCharCode("****"))
                let status = AEDeterminePermissionToAutomateTarget(address, wildcard, wildcard, false)

                switch status {
                case noErr: continuation.resume(returning: .granted)
                case OSStatus(errAEEventWouldRequireUserConsent): continuation.resume(returning: .notDetermined)
                case OSStatus(errAEEventNotPermitted): continuation.resume(returning: .denied)
                default: continuation.resume(returning: .unknown)
                }
            }
        }
    }

    // MARK: Conversion

    static func convert(_ descriptor: NSAppleEventDescriptor) -> AppleScriptValue {
        let type = descriptor.descriptorType

        switch type {
        case fourCharCode("list"):
            guard descriptor.numberOfItems > 0 else { return .list([]) }
            return .list((1...descriptor.numberOfItems).map { index in
                descriptor.atIndex(index).map(convert) ?? .none
            })

        case fourCharCode("utxt"), fourCharCode("utf8"), fourCharCode("TEXT"):
            return .string(descriptor.stringValue ?? "")

        case fourCharCode("doub"), fourCharCode("sing"), fourCharCode("long"),
             fourCharCode("shor"), fourCharCode("comp"), fourCharCode("magn"):
            return .number(descriptor.doubleValue)

        case fourCharCode("true"):
            return .boolean(true)
        case fourCharCode("fals"):
            return .boolean(false)
        case fourCharCode("bool"):
            return .boolean(descriptor.booleanValue)

        case fourCharCode("null"), fourCharCode("msng"):
            return .none

        default:
            return .data(descriptor.data)
        }
    }

    static func fourCharCode(_ code: String) -> DescType {
        code.utf8.prefix(4).reduce(0) { ($0 << 8) | DescType($1) }
    }
}
