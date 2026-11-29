import NexIslandCore
import SwiftUI

/// Colour for a priority level. One definition, used by the row, the editor and
/// the quick-add menu.
enum TodoPriorityStyle {
    static func tint(for priority: TaskPriority) -> Color {
        switch priority {
        case .high: Color(red: 1.0, green: 0.45, blue: 0.38)
        case .medium: Color(red: 1.0, green: 0.78, blue: 0.35)
        case .low: Color(red: 0.55, green: 0.78, blue: 0.95)
        }
    }
}
