import NexIslandCore
import NexIslandShell
import SwiftUI

struct WeatherWidgetView: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: WeatherViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let errorMessage = viewModel.errorMessage {
                IslandErrorBanner(message: errorMessage) { Task { await viewModel.refresh() } }
            }
            if !viewModel.hasLocation || viewModel.isChoosingLocation {
                LocationSearchView(viewModel: viewModel)
            } else if let report = viewModel.report {
                forecast(report)
            } else {
                IslandEmptyState(
                    systemImage: viewModel.isLoading ? "hourglass" : "cloud",
                    title: viewModel.isLoading ? "Fetching the weather…" : "No forecast yet",
                    actionTitle: viewModel.isLoading ? nil : "Try again"
                ) { Task { await viewModel.refresh() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func forecast(_ report: WeatherReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "location.fill").font(.system(size: 9))
                Text(report.location.displayName).lineLimit(1)
                Spacer(minLength: 6)
                TimelineView(.everyMinute) { context in
                    Text(viewModel.updatedLabel(at: context.date))
                }
                IslandChip(title: report.unit.symbol) {
                    Task { await viewModel.setUnit(report.unit == .celsius ? .fahrenheit : .celsius) }
                }
                IslandChip(title: "Change", systemImage: "magnifyingglass") { viewModel.isChoosingLocation = true }
                IslandChip(title: "", systemImage: viewModel.isLoading ? "hourglass" : "arrow.clockwise") {
                    Task { await viewModel.refresh() }
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(theme.textSecondary)

            HStack(alignment: .top, spacing: 18) {
                current(report)
                    .frame(width: 190, alignment: .leading)
                VStack(alignment: .leading, spacing: 8) {
                    hourly(report)
                    daily(report)
                }
            }
        }
    }

    private func current(_ report: WeatherReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: report.condition.systemImage(isDay: report.isDay))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 34))
                Text(WeatherReport.format(report.temperature))
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
            }
            Text(report.condition.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.textPrimary)
            if let today = report.today {
                Text("H \(WeatherReport.format(today.high))  L \(WeatherReport.format(today.low))")
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(theme.textSecondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                if let feels = report.apparentTemperature {
                    Label("Feels like \(WeatherReport.format(feels))", systemImage: "thermometer.medium")
                }
                if let humidity = report.humidity { Label("\(humidity)% humidity", systemImage: "humidity") }
                if let wind = report.windSpeed { Label("\(Int(wind.rounded())) km/h wind", systemImage: "wind") }
            }
            .font(.system(size: 10))
            .foregroundStyle(theme.textSecondary)
            .padding(.top, 4)
        }
    }

    private func hourly(_ report: WeatherReport) -> some View {
        IslandCard {
            HStack(spacing: 0) {
                ForEach(report.upcomingHours(from: Date())) { hour in
                    VStack(spacing: 4) {
                        Text(viewModel.hourLabel(hour.time)).font(.system(size: 9)).foregroundStyle(theme.textSecondary)
                        Image(systemName: hour.condition.systemImage(isDay: true))
                            .symbolRenderingMode(.multicolor).font(.system(size: 12))
                        Text(WeatherReport.format(hour.temperature))
                            .font(.system(size: 11, weight: .medium)).monospacedDigit()
                            .foregroundStyle(theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func daily(_ report: WeatherReport) -> some View {
        let lowest = report.daily.map(\.low).min() ?? 0
        let highest = report.daily.map(\.high).max() ?? 1
        let span = max(1, highest - lowest)

        return VStack(spacing: 3) {
            ForEach(Array(report.daily.enumerated()), id: \.offset) { index, day in
                HStack(spacing: 8) {
                    Text(viewModel.dayLabel(day.date, index: index)).frame(width: 40, alignment: .leading)
                    Image(systemName: day.condition.systemImage(isDay: true))
                        .symbolRenderingMode(.multicolor).frame(width: 18)
                    Text(day.precipitationChance.map { $0 >= 20 ? "\($0)%" : "" } ?? "")
                        .frame(width: 30, alignment: .leading)
                        .foregroundStyle(Color(red: 0.45, green: 0.75, blue: 1))
                    Text(WeatherReport.format(day.low)).frame(width: 30, alignment: .trailing).foregroundStyle(theme.textSecondary)
                    GeometryReader { geometry in
                        let start = (day.low - lowest) / span
                        let width = max(0.04, (day.high - day.low) / span)
                        Capsule().fill(theme.fill(0.1))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(LinearGradient(colors: [.cyan, .orange], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: geometry.size.width * width)
                                    .offset(x: geometry.size.width * start)
                            }
                    }
                    .frame(height: 4)
                    Text(WeatherReport.format(day.high)).frame(width: 30, alignment: .leading)
                }
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
            }
        }
    }
}

struct LocationSearchView: View {

    @Environment(\.islandTheme) private var theme
    @Bindable var viewModel: WeatherViewModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                TextField("Search for a city", text: Binding(get: { viewModel.query }, set: { viewModel.updateQuery($0) }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textPrimary)
                    .focused($focused)
                if viewModel.isSearching { ProgressView().controlSize(.small) }
                if viewModel.hasLocation {
                    IslandChip(title: "Cancel") { viewModel.isChoosingLocation = false }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.fill(0.06)) }

            if viewModel.results.isEmpty {
                IslandEmptyState(
                    systemImage: "cloud.sun",
                    title: viewModel.query.count < 2 ? "Pick a city" : (viewModel.isSearching ? "Searching…" : "No matches"),
                    message: "Weather comes from Open-Meteo. Only the city you search for, and the chosen place's coordinates, leave this Mac."
                )
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(viewModel.results) { place in
                            Button { Task { await viewModel.choose(place) } } label: {
                                HStack {
                                    Image(systemName: "mappin").foregroundStyle(theme.accent)
                                    Text(place.displayName).foregroundStyle(theme.textPrimary)
                                    Spacer()
                                }
                                .font(.system(size: 12))
                                .padding(.horizontal, 8).padding(.vertical, 6)
                                .background { RoundedRectangle(cornerRadius: 7).fill(theme.fill(0.04)) }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .onAppear { focused = true }
    }
}

struct WeatherCompactAccessory: View {
    @Environment(\.islandTheme) private var theme
    let report: WeatherReport

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: report.condition.systemImage(isDay: report.isDay))
                .symbolRenderingMode(.multicolor).font(.system(size: 10))
            Text(WeatherReport.format(report.temperature))
                .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(theme.textPrimary)
        }
        .help("\(report.condition.title) in \(report.location.name)")
    }
}
