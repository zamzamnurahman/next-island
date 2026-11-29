import NexIslandCore
import SwiftUI

/// Bridges a calendar's stored colour components into SwiftUI.
enum CalendarEventStyle {
    static func tint(for event: CalendarEvent, fallback: Color) -> Color {
        guard let components = event.calendarColor else { return fallback }
        return Color(
            .sRGB,
            red: components.red,
            green: components.green,
            blue: components.blue,
            opacity: components.alpha
        )
    }
}
