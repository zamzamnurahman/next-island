import NexIslandCore

/// Abstraction over display discovery, so the window layer can be driven by a
/// stub in tests and previews instead of real hardware.
@MainActor
public protocol NotchDetecting: AnyObject {
    /// Geometry for the display the island should currently occupy.
    func currentGeometry() -> NotchGeometry?

    /// Geometry for every attached display, in AppKit's order.
    func allGeometries() -> [NotchGeometry]
}
