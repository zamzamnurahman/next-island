import Carbon.HIToolbox
import Foundation
import NexIslandCore

/// A system-wide shortcut through Carbon's `RegisterEventHotKey`.
///
/// Still the right tool on current macOS: it is the only global-shortcut API
/// that needs **no** Accessibility or Input Monitoring permission, because the
/// system delivers just the one registered combination rather than letting the
/// app watch the keyboard. An `NSEvent` global key monitor would see every
/// keystroke and require exactly the permission prompt NexIsland avoids.
@MainActor
public final class CarbonHotKeyRegistrar: GlobalHotKeyRegistering {

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var handler: (@MainActor () -> Void)?

    /// "NXIS"
    private static let signature: OSType = 0x4E58_4953

    public init() {}

    @discardableResult
    public func register(_ preset: HotKeyPreset, handler: @escaping @MainActor () -> Void) -> Bool {
        unregister()
        guard let binding = preset.binding else { return true }

        self.handler = handler
        installHandlerIfNeeded()

        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(
            binding.keyCode,
            Self.carbonModifiers(binding.modifiers),
            identifier,
            GetApplicationEventTarget(),
            0,
            &reference
        )

        guard status == noErr, let reference else {
            IslandLog.app.error("Global shortcut \(preset.title, privacy: .public) was refused (\(status))")
            self.handler = nil
            return false
        }

        hotKeyRef = reference
        IslandLog.app.info("Global shortcut \(preset.title, privacy: .public) registered")
        return true
    }

    public func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        handler = nil
    }

    fileprivate func fire() {
        handler?()
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let context = Unmanaged.passUnretained(self).toOpaque()

        // A C callback cannot capture, so the registrar travels as user data.
        // Carbon delivers hot-key events on the main thread.
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let registrar = Unmanaged<CarbonHotKeyRegistrar>.fromOpaque(userData).takeUnretainedValue()
                MainActor.assumeIsolated { registrar.fire() }
                return noErr
            },
            1,
            &spec,
            context,
            &handlerRef
        )
    }

    static func carbonModifiers(_ modifiers: HotKeyPreset.Modifiers) -> UInt32 {
        var result: UInt32 = 0
        if modifiers.contains(.command) { result |= UInt32(cmdKey) }
        if modifiers.contains(.option) { result |= UInt32(optionKey) }
        if modifiers.contains(.control) { result |= UInt32(controlKey) }
        if modifiers.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }
}
