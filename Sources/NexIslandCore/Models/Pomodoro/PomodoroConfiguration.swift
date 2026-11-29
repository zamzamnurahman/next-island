import Foundation

/// Timer durations. Defaults are the classic Pomodoro figures from the plan.
public struct PomodoroConfiguration: Equatable, Codable, Sendable {

    public var focusDuration: TimeInterval
    public var shortBreakDuration: TimeInterval
    public var longBreakDuration: TimeInterval

    /// Focus sessions completed before a long break is offered.
    public var longBreakInterval: Int

    /// Start the next phase automatically when one finishes.
    public var autoAdvance: Bool

    public init(
        focusDuration: TimeInterval = 25 * 60,
        shortBreakDuration: TimeInterval = 5 * 60,
        longBreakDuration: TimeInterval = 15 * 60,
        longBreakInterval: Int = 4,
        autoAdvance: Bool = false
    ) {
        self.focusDuration = focusDuration
        self.shortBreakDuration = shortBreakDuration
        self.longBreakDuration = longBreakDuration
        self.longBreakInterval = max(1, longBreakInterval)
        self.autoAdvance = autoAdvance
    }

    public static let `default` = PomodoroConfiguration()

    /// Durations a user may pick in settings, in minutes.
    public static let selectableFocusMinutes: [Int] = [15, 20, 25, 30, 45, 50, 60]
    public static let selectableShortBreakMinutes: [Int] = [3, 5, 8, 10]
    public static let selectableLongBreakMinutes: [Int] = [10, 15, 20, 30]

    public func duration(of phase: PomodoroPhase) -> TimeInterval {
        switch phase {
        case .focus: focusDuration
        case .shortBreak: shortBreakDuration
        case .longBreak: longBreakDuration
        }
    }
}
