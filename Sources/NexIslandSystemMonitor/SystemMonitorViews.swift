import NexIslandCore
import NexIslandShell
import SwiftUI

struct SystemMonitorView: View {

    @Environment(\.islandTheme) private var theme
    let viewModel: SystemMonitorViewModel

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            cpu
            memory
            network
            battery
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task { await viewModel.monitor() }
    }

    private var cpu: some View {
        MetricCard(title: "CPU", systemImage: "cpu") {
            Text(viewModel.snapshot?.cpuUsage.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
        } detail: {
            Sparkline(values: viewModel.cpuHistory.values, maximum: 1, tint: theme.accent)
        }
    }

    private var memory: some View {
        let snapshot = viewModel.snapshot
        return MetricCard(title: "Memory", systemImage: "memorychip") {
            Text(snapshot.map { SystemMetricsCalculator.formatBytes(Double($0.memoryUsed)) } ?? "—")
        } detail: {
            VStack(alignment: .leading, spacing: 4) {
                Meter(fraction: snapshot?.memoryFraction ?? 0, tint: meterTint(snapshot?.memoryFraction ?? 0))
                Text(snapshot.map { "of \(SystemMetricsCalculator.formatBytes(Double($0.memoryTotal)))" } ?? "")
                    .font(.system(size: 9)).foregroundStyle(theme.textSecondary)
            }
        }
    }

    private var network: some View {
        let snapshot = viewModel.snapshot
        return MetricCard(title: "Network", systemImage: "arrow.up.arrow.down") {
            HStack(spacing: 8) {
                Label(snapshot?.downloadRate.map(SystemMetricsCalculator.formatRate) ?? "—", systemImage: "arrow.down")
                Label(snapshot?.uploadRate.map(SystemMetricsCalculator.formatRate) ?? "—", systemImage: "arrow.up")
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
        } detail: {
            let peak = max(viewModel.downloadHistory.values.max() ?? 1, 1)
            Sparkline(values: viewModel.downloadHistory.values, maximum: peak, tint: .cyan)
        }
    }

    @ViewBuilder
    private var battery: some View {
        if let battery = viewModel.snapshot?.battery {
            MetricCard(title: "Battery", systemImage: batterySymbol(battery)) {
                Text("\(Int((battery.level * 100).rounded()))%")
            } detail: {
                VStack(alignment: .leading, spacing: 4) {
                    Meter(fraction: battery.level, tint: battery.level < 0.2 && !battery.isCharging ? .red : .green)
                    Text(battery.isCharging ? "Charging" : (battery.isOnACPower ? "On power adapter" : "On battery"))
                        .font(.system(size: 9)).foregroundStyle(theme.textSecondary)
                }
            }
        } else {
            MetricCard(title: "Power", systemImage: "powerplug") {
                Text("AC")
            } detail: {
                Text("No battery in this Mac").font(.system(size: 9)).foregroundStyle(theme.textSecondary)
            }
        }
    }

    private func meterTint(_ fraction: Double) -> Color {
        fraction > 0.9 ? .red : (fraction > 0.75 ? .orange : theme.accent)
    }

    private func batterySymbol(_ battery: SystemSample.Battery) -> String {
        if battery.isCharging { return "battery.100.bolt" }
        switch battery.level {
        case ..<0.15: return "battery.0"
        case ..<0.4: return "battery.25"
        case ..<0.65: return "battery.50"
        case ..<0.9: return "battery.75"
        default: return "battery.100"
        }
    }
}

struct MetricCard<Value: View, Detail: View>: View {
    @Environment(\.islandTheme) private var theme
    let title: String
    let systemImage: String
    @ViewBuilder let value: Value
    @ViewBuilder let detail: Detail

    var body: some View {
        IslandCard {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: systemImage)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                value
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)
                detail.frame(height: 26, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct Meter: View {
    @Environment(\.islandTheme) private var theme
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.fill(0.12))
                Capsule().fill(tint).frame(width: geometry.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: 5)
    }
}

/// A line over recent values. Draws nothing until there are two points.
struct Sparkline: View {
    let values: [Double]
    let maximum: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            if values.count > 1 {
                let step = geometry.size.width / CGFloat(max(1, values.count - 1))
                let height = geometry.size.height
                Path { path in
                    for (index, value) in values.enumerated() {
                        let point = CGPoint(
                            x: CGFloat(index) * step,
                            y: height - height * CGFloat(min(1, max(0, value / max(maximum, .leastNonzeroMagnitude))))
                        )
                        index == 0 ? path.move(to: point) : path.addLine(to: point)
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct LowBatteryAccessory: View {
    let level: Double
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "battery.25").foregroundStyle(.red)
            Text("\(Int((level * 100).rounded()))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white)
        }
        .font(.system(size: 10))
        .help("Battery low")
    }
}
