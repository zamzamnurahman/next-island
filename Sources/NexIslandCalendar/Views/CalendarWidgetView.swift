import NexIslandCore
import NexIslandShell
import SwiftUI

/// The Calendar dashboard: agenda or month, plus quick event creation.
///
/// Access is a first-class state here rather than an error. Every outcome —
/// unavailable, not yet asked, denied, write-only, granted — has its own
/// explanation, because "my calendar is empty" and "NexIsland cannot see my
/// calendar" are very different problems for the person looking at it.
struct CalendarWidgetView: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: CalendarViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let errorMessage = viewModel.errorMessage {
                IslandErrorBanner(message: errorMessage) { viewModel.dismissError() }
            }

            switch viewModel.access {
            case .fullAccess:
                grantedContent
            case .notDetermined:
                permissionPrompt
            case .denied, .restricted:
                deniedState
            case .writeOnly:
                writeOnlyState
            case .unavailable(let reason):
                IslandEmptyState(
                    systemImage: "shippingbox",
                    title: "Calendar needs the bundled app",
                    message: reason
                )
            }
        }
    }

    // MARK: Granted

    private var grantedContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbar

            if viewModel.isComposing {
                QuickEventComposer(viewModel: viewModel)
            }

            switch viewModel.mode {
            case .agenda: agenda
            case .month: month
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            ForEach(CalendarViewModel.Mode.allCases, id: \.self) { mode in
                IslandChip(
                    title: mode.title,
                    systemImage: mode.systemImage,
                    isSelected: viewModel.mode == mode
                ) {
                    withAnimation(IslandAnimation.content) { viewModel.mode = mode }
                }
            }

            Spacer(minLength: 6)

            if viewModel.canCreateEvents, !viewModel.isComposing {
                IslandChip(title: "New event", systemImage: "plus") {
                    viewModel.beginComposing()
                }
            }
        }
    }

    private var agenda: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let next = viewModel.nextEvent {
                    NextEventCard(viewModel: viewModel, event: next)
                }

                section(title: "Today", events: viewModel.todayEvents, showsDay: false, emptyMessage: "Nothing on today.")

                if !viewModel.upcomingEvents.isEmpty {
                    section(title: "Next up", events: viewModel.upcomingEvents, showsDay: true, emptyMessage: nil)
                }
            }
            .padding(.bottom, 4)
        }
        .scrollIndicators(.automatic)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var month: some View {
        VStack(alignment: .leading, spacing: 8) {
            MonthGridView(viewModel: viewModel)

            Divider().overlay(theme.hairline)

            VStack(alignment: .leading, spacing: 5) {
                IslandSectionHeader(viewModel.dayLabel(for: viewModel.selectedDate))

                if viewModel.selectedDayEvents.isEmpty {
                    Text("Nothing scheduled.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                } else {
                    ScrollView {
                        VStack(spacing: 3) {
                            ForEach(viewModel.selectedDayEvents) { event in
                                row(for: event, showsDay: false)
                            }
                        }
                    }
                    .scrollIndicators(.automatic)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func section(
        title: String,
        events: [CalendarEvent],
        showsDay: Bool,
        emptyMessage: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            IslandSectionHeader(title, trailingText: events.isEmpty ? nil : "\(events.count)")

            if events.isEmpty {
                if let emptyMessage {
                    Text(emptyMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
            } else {
                ForEach(events) { event in
                    row(for: event, showsDay: showsDay)
                }
            }
        }
    }

    private func row(for event: CalendarEvent, showsDay: Bool) -> some View {
        TimelineView(.everyMinute) { context in
            AgendaRowView(
                event: event,
                timeLabel: viewModel.timeLabel(for: event),
                showsDay: showsDay,
                dayLabel: viewModel.dayLabel(for: event.startDate),
                isInProgress: event.isInProgress(at: context.date)
            )
        }
    }

    // MARK: Access states

    private var permissionPrompt: some View {
        IslandEmptyState(
            systemImage: "calendar.badge.clock",
            title: "Show your calendar in the island",
            message: "NexIsland reads your events to show today's agenda and count down to the next one. Nothing leaves your Mac.",
            actionTitle: viewModel.isRequestingAccess ? "Waiting…" : "Allow access"
        ) {
            Task { await viewModel.requestAccess() }
        }
    }

    private var deniedState: some View {
        IslandEmptyState(
            systemImage: "lock",
            title: "Calendar access is off",
            message: "Turn NexIsland on under System Settings › Privacy & Security › Calendars, then re-open this tab."
        )
    }

    private var writeOnlyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbar
            if viewModel.isComposing {
                QuickEventComposer(viewModel: viewModel)
            }
            IslandEmptyState(
                systemImage: "square.and.pencil",
                title: "Add-only access",
                message: "NexIsland can create events but not read them. Grant full access under System Settings › Privacy & Security › Calendars to see your agenda."
            )
        }
    }
}
