import Foundation
import NexIslandCore
import SwiftData

/// SwiftData implementation of `PomodoroSessionStoring`.
@MainActor
public final class SwiftDataPomodoroSessionStore: PomodoroSessionStoring {

    private let context: ModelContext
    private let calendar: Calendar

    public init(stack: IslandDataStack, calendar: Calendar = .current) {
        self.context = stack.context
        self.calendar = calendar
    }

    public func record(_ session: CompletedPomodoroSession) throws {
        context.insert(PomodoroSessionRecord(session))
        try context.save()
    }

    public func sessions(onDayOf date: Date) throws -> [CompletedPomodoroSession] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return try sessions(from: day.start, to: day.end)
    }

    public func sessions(from start: Date, to end: Date) throws -> [CompletedPomodoroSession] {
        let descriptor = FetchDescriptor<PomodoroSessionRecord>(
            predicate: #Predicate { $0.endedAt >= start && $0.endedAt < end },
            sortBy: [SortDescriptor(\.endedAt, order: .forward)]
        )
        return try context.fetch(descriptor).compactMap(\.domainValue)
    }
}
