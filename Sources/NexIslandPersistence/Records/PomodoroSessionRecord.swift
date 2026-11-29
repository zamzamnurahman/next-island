import Foundation
import NexIslandCore
import SwiftData

/// SwiftData's stored form of a finished Pomodoro interval.
@Model
public final class PomodoroSessionRecord {

    @Attribute(.unique) public var id: UUID
    /// `PomodoroPhase.rawValue`.
    public var phaseRaw: String
    public var startedAt: Date
    public var endedAt: Date
    public var plannedDuration: TimeInterval
    public var ranToCompletion: Bool

    public init(
        id: UUID,
        phaseRaw: String,
        startedAt: Date,
        endedAt: Date,
        plannedDuration: TimeInterval,
        ranToCompletion: Bool
    ) {
        self.id = id
        self.phaseRaw = phaseRaw
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedDuration = plannedDuration
        self.ranToCompletion = ranToCompletion
    }

    public convenience init(_ session: CompletedPomodoroSession) {
        self.init(
            id: session.id,
            phaseRaw: session.phase.rawValue,
            startedAt: session.startedAt,
            endedAt: session.endedAt,
            plannedDuration: session.plannedDuration,
            ranToCompletion: session.ranToCompletion
        )
    }

    /// `nil` when the stored phase is not one this build understands, so a
    /// future phase cannot corrupt today's statistics.
    public var domainValue: CompletedPomodoroSession? {
        guard let phase = PomodoroPhase(rawValue: phaseRaw) else { return nil }
        return CompletedPomodoroSession(
            id: id,
            phase: phase,
            startedAt: startedAt,
            endedAt: endedAt,
            plannedDuration: plannedDuration,
            ranToCompletion: ranToCompletion
        )
    }
}
