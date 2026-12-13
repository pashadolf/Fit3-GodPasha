import SwiftUI
import Charts
import Fit3Kit

enum HealthMetricKind: String, Identifiable, CaseIterable {
    case activity
    case heartRate
    case spo2
    case stress
    case sleep
    case workouts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .activity: return "Daily Activity"
        case .heartRate: return "Heart Rate"
        case .spo2: return "Blood Oxygen (SpO2)"
        case .stress: return "Stress"
        case .sleep: return "Sleep"
        case .workouts: return "Workouts"
        }
    }

    var icon: String {
        switch self {
        case .activity: return "flame.fill"
        case .heartRate: return "heart.fill"
        case .spo2: return "lungs.fill"
        case .stress: return "brain.head.profile"
        case .sleep: return "bed.double.fill"
        case .workouts: return "figure.run"
        }
    }

    var accentColor: Color {
        switch self {
        case .activity: return .orange
        case .heartRate: return .red
        case .spo2: return .cyan
        case .stress: return .purple
        case .sleep: return .indigo
        case .workouts: return .mint
        }
    }

    var unit: String {
        switch self {
        case .activity: return "steps"
        case .heartRate: return "BPM"
        case .spo2: return "%"
        case .stress: return "/100"
        case .sleep: return "min"
        case .workouts: return "min"
        }
    }
}

enum TimeRangePeriod: String, CaseIterable, Identifiable {
    case daily = "Daily"
    case weekly = "Weekly"
    case monthly = "Monthly"

    var id: String { rawValue }

    var daysBack: Int {
        switch self {
        case .daily: return 1
        case .weekly: return 7
        case .monthly: return 30
        }
    }
}

private struct ChartPoint: Identifiable {
    let id = UUID()
    let date: Date
    let label: String
    let value: Double
}

struct HealthMetricDetailSheet: View {
    let kind: HealthMetricKind
    @EnvironmentObject var bandHealth: BandHealthStore
    @Environment(\.dismiss) private var dismiss
    @State private var period: TimeRangePeriod = .weekly

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("Time Range", selection: $period) {
                        ForEach(TimeRangePeriod.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)

                    chartCard
                    summaryStatsCard
                    trendAnalysisCard

                    if kind == .workouts {
                        workoutsListCard
                    } else if kind == .sleep, let latest = bandHealth.history.sleeps.last {
                        sleepBreakdownCard(latest)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    #if compiler(>=6.2)
                    if #available(iOS 26.0, *) {
                        Button("Done") { dismiss() }
                            .buttonStyle(.glassProminent)
                            .tint(.blue)
                    } else {
                        Button("Done") { dismiss() }
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                    }
                    #else
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                    #endif
                }
            }
        }
    }

    // MARK: - Chart Card

    private var chartCard: some View {
        let points = buildPoints()
        return DashboardCard {
            CardHeader(
                title: "\(period.rawValue) Trend",
                icon: kind.icon,
                color: kind.accentColor,
                trailing: "\(points.count) pt\(points.count == 1 ? "" : "s")"
            )

            if points.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No \(kind.title.lowercased()) history for this period yet. Sync your Galaxy Fit3 to build your 30-day archive.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                Chart(points) { pt in
                    switch kind {
                    case .activity, .sleep, .workouts:
                        let barUnit: Calendar.Component = (kind == .activity && period == .daily) ? .hour : .day
                        BarMark(
                            x: .value("Time", pt.date, unit: barUnit),
                            y: .value(kind.unit, pt.value)
                        )
                        .foregroundStyle(kind.accentColor.gradient)
                        .cornerRadius(6)
                        if kind == .activity {
                            RuleMark(y: .value("Goal", 7000))
                                .foregroundStyle(Color.green.opacity(0.65))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        }
                    case .heartRate, .spo2, .stress:
                        AreaMark(
                            x: .value("Time", pt.date),
                            y: .value(kind.unit, pt.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [kind.accentColor.opacity(0.32), kind.accentColor.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Time", pt.date),
                            y: .value(kind.unit, pt.value)
                        )
                        .foregroundStyle(kind.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        PointMark(
                            x: .value("Time", pt.date),
                            y: .value(kind.unit, pt.value)
                        )
                        .foregroundStyle(kind.accentColor)
                        .symbolSize(24)
                    }
                }
                .frame(height: 220)
                .chartXAxis {
                    switch period {
                    case .daily:
                        AxisMarks(values: .stride(by: .hour, count: 4)) {
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.hour())
                        }
                    case .weekly:
                        AxisMarks(values: .stride(by: .day, count: 1)) {
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                        }
                    case .monthly:
                        AxisMarks(values: .stride(by: .day, count: 5)) {
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
            }
        }
    }

    // MARK: - Min / Max / Avg Card

    private var summaryStatsCard: some View {
        let values = buildPoints().map(\.value)
        let minVal = values.min()
        let maxVal = values.max()
        let avgVal = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)

        return HStack(spacing: 10) {
            statMiniCard(title: "Min", value: formatMetric(minVal))
            statMiniCard(title: "Avg", value: formatMetric(avgVal))
            statMiniCard(title: "Max", value: formatMetric(maxVal))
        }
    }

    private func statMiniCard(title: String, value: String) -> some View {
        DashboardCard {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(kind.accentColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    // MARK: - Trend Analysis Card

    private var trendAnalysisCard: some View {
        DashboardCard {
            CardHeader(title: "Trend Analysis", icon: "waveform.path.ecg", color: kind.accentColor)
            Text(trendAnalysisText())
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Supplemental Cards

    private func sleepBreakdownCard(_ session: HealthCodec.SleepSession) -> some View {
        DashboardCard {
            CardHeader(title: "Latest Sleep Stages", icon: "moon.stars.fill", color: .indigo)
            HStack(spacing: 12) {
                stagePill("Deep", minutes: session.deepMinutes, color: .indigo)
                stagePill("Light", minutes: session.lightMinutes, color: .blue)
                stagePill("REM", minutes: session.remMinutes, color: .purple)
                stagePill("Awake", minutes: session.awakeMinutes, color: .orange)
            }
        }
    }

    private func stagePill(_ label: String, minutes: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(minutes)m")
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var workoutsListCard: some View {
        let cutoff = Calendar.current.date(byAdding: .day, value: -period.daysBack, to: Date()) ?? Date.distantPast
        let filtered = bandHealth.history.workouts.filter { $0.end >= cutoff }.reversed()

        return DashboardCard {
            CardHeader(title: "Recorded Workouts", icon: "list.bullet", color: .mint)
            if filtered.isEmpty {
                Text("No workouts recorded in this \(period.rawValue.lowercased()) window.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(filtered.enumerated()), id: \.offset) { _, w in
                    let mins = max(1, Int(w.end.timeIntervalSince(w.start) / 60))
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.name).font(.subheadline.weight(.semibold))
                            Text(w.start.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(mins) min · \(w.calories) kcal")
                                .font(.caption.bold().monospacedDigit())
                            if w.distanceMeters > 0 {
                                Text(String(format: "%.2f km", Double(w.distanceMeters) / 1000.0))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Divider()
                }
            }
        }
    }

    // MARK: - Data Aggregation

    private func buildPoints() -> [ChartPoint] {
        let cal = Calendar.current
        let now = Date()
        let cutoff: Date = {
            if period == .daily {
                return cal.startOfDay(for: now)
            }
            return cal.date(byAdding: .day, value: -period.daysBack, to: cal.startOfDay(for: now)) ?? now
        }()

        let df = DateFormatter()
        df.dateFormat = period == .monthly ? "M/d" : "EEE"

        switch kind {
        case .activity:
            if period == .daily {
                let hourly = bandHealth.history.hourlySteps.filter { $0.date >= cutoff }
                return hourly.map {
                    ChartPoint(date: $0.date, label: $0.date.formatted(date: .omitted, time: .shortened), value: Double($0.steps))
                }
            }
            let entries = bandHealth.history.dailyActivities.filter { $0.date >= cutoff }
            return entries.map {
                ChartPoint(date: $0.date, label: df.string(from: $0.date), value: Double($0.steps))
            }

        case .heartRate:
            let samples = bandHealth.history.heartRates.filter { $0.timestamp >= cutoff }
            if period == .daily {
                return aggregateMinuteAverage(samples.map { ($0.timestamp, Double($0.bpm)) })
            }
            return aggregateDailyAverage(samples.map { ($0.timestamp, Double($0.bpm)) }, formatter: df)

        case .spo2:
            let samples = bandHealth.history.spo2s.filter { $0.timestamp >= cutoff }
            if period == .daily {
                return aggregateMinuteAverage(samples.map { ($0.timestamp, Double($0.percent)) })
            }
            return aggregateDailyAverage(samples.map { ($0.timestamp, Double($0.percent)) }, formatter: df)

        case .stress:
            let samples = bandHealth.history.stresses.filter { $0.timestamp >= cutoff }
            if period == .daily {
                return aggregateMinuteAverage(samples.map { ($0.timestamp, Double($0.level)) })
            }
            return aggregateDailyAverage(samples.map { ($0.timestamp, Double($0.level)) }, formatter: df)

        case .sleep:
            let sessions = bandHealth.history.sleeps.filter { $0.end >= cutoff }.sorted { $0.end < $1.end }
            return sessions.map {
                ChartPoint(date: $0.end, label: df.string(from: $0.end), value: Double($0.totalMinutes))
            }

        case .workouts:
            let list = bandHealth.history.workouts.filter { $0.end >= cutoff }.sorted { $0.start < $1.start }
            return list.map {
                let mins = max(1, Int($0.end.timeIntervalSince($0.start) / 60))
                return ChartPoint(date: $0.start, label: df.string(from: $0.start), value: Double(mins))
            }
        }
    }

    private func aggregateMinuteAverage(_ pairs: [(Date, Double)]) -> [ChartPoint] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: pairs) { pair -> Date in
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: pair.0)
            return cal.date(from: comps) ?? pair.0
        }
        return grouped.keys.sorted().map { minuteDate in
            let vals = grouped[minuteDate]!.map(\.1)
            let avg = vals.reduce(0, +) / Double(vals.count)
            return ChartPoint(
                date: minuteDate,
                label: minuteDate.formatted(date: .omitted, time: .shortened),
                value: avg
            )
        }
    }

    private func aggregateDailyAverage(_ pairs: [(Date, Double)], formatter: DateFormatter) -> [ChartPoint] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: pairs) { cal.startOfDay(for: $0.0) }
        return grouped.keys.sorted().map { day in
            let vals = grouped[day]!.map(\.1)
            let avg = vals.reduce(0, +) / Double(vals.count)
            return ChartPoint(date: day, label: formatter.string(from: day), value: avg)
        }
    }

    private func formatMetric(_ value: Double?) -> String {
        guard let value else { return "—" }
        if kind == .sleep {
            let mins = Int(value.rounded())
            return "\(mins / 60)h \(mins % 60)m"
        }
        return "\(Int(value.rounded())) \(kind.unit)"
    }

    private func trendAnalysisText() -> String {
        let pts = buildPoints()
        guard !pts.isEmpty else {
            return "Sync your Galaxy Fit3 regularly to unlock \(period.rawValue.lowercased()) trend insights."
        }
        let values = pts.map(\.value)
        let avg = values.reduce(0, +) / Double(values.count)
        let latest = values.last ?? avg

        switch kind {
        case .activity:
            let pct = Int((avg / 7_000.0 * 100.0).rounded())
            return "Averaging \(Int(avg.rounded())) steps (\(pct)% of your 7,000-step scientific daily target) across \(pts.count) day(s). Daily targets: 7,000 steps · 5.0 km · 250 kcal · 10 floors."
        case .heartRate:
            return "Average heart rate is \(Int(avg.rounded())) BPM with a latest reading of \(Int(latest.rounded())) BPM."
        case .spo2:
            return avg >= 95
                ? "Blood oxygen averages \(Int(avg.rounded()))%, within the typical 95–100% healthy range."
                : "Blood oxygen averages \(Int(avg.rounded()))%. Ensure a snug band fit when measuring SpO2."
        case .stress:
            let level = avg < 30 ? "relaxed" : avg < 60 ? "moderate" : "elevated"
            return "Your \(period.rawValue.lowercased()) stress average is \(Int(avg.rounded()))/100 (\(level))."
        case .sleep:
            let mins = Int(avg.rounded())
            return "Averaging \(mins / 60)h \(mins % 60)m of sleep per session across \(pts.count) recorded night(s)."
        case .workouts:
            let totalMins = Int(values.reduce(0, +).rounded())
            return "Completed \(pts.count) workout(s) totaling \(totalMins) minutes in this \(period.rawValue.lowercased()) period."
        }
    }
}
