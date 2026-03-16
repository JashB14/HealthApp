//
//  Sleepview.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//

import SwiftUI
import Charts

struct SleepView: View {
    @ObservedObject var healthManager: HealthManager
    private let analyzer = HealthAnalyzer()

    var result: AnalysisResult { analyzer.analyze(manager: healthManager) }

    var avgSleepHours: Double {
        let h = healthManager.sleepSamples.prefix(7).map(\.totalHours)
        return h.isEmpty ? 0 : h.reduce(0,+) / Double(h.count)
    }

    var avgQuality: Double {
        let q = healthManager.sleepSamples.prefix(7).map(\.qualityScore)
        return q.isEmpty ? 0 : q.reduce(0,+) / Double(q.count)
    }

    var sleepDebt: Double {
        // Cumulative deficit vs 8hr target over last 7 days
        let recent = healthManager.sleepSamples.prefix(7)
        return recent.reduce(0) { $0 + max(0, 8 - $1.totalHours) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    // Summary row
                    SleepSummaryCard(
                        avgHours: avgSleepHours,
                        avgQuality: avgQuality,
                        sleepDebt: sleepDebt,
                        mindfulMins: healthManager.mindfulMinuteValues.first ?? 0
                    )

                    // Sleep stage breakdown
                    if !healthManager.sleepSamples.isEmpty {
                        SleepStageChart(samples: Array(healthManager.sleepSamples.prefix(7)))
                        SleepDurationChart(samples: Array(healthManager.sleepSamples.prefix(14)))
                    } else {
                        NoSleepDataCard()
                    }

                    // Mindfulness
                    MindfulnessCard(values: healthManager.mindfulMinuteValues)

                    // Audio exposure
                    AudioExposureCard(values: healthManager.audioExposureValues)

                    // Sleep-activity correlation
                    SleepActivityCorrelationCard(
                        sleepSamples: healthManager.sleepSamples,
                        stepValues: healthManager.stepValues
                    )
                }
                .padding()
            }
            .navigationTitle("Sleep & Recovery")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

// MARK: - Sleep Summary

struct SleepSummaryCard: View {
    var avgHours: Double
    var avgQuality: Double
    var sleepDebt: Double
    var mindfulMins: Double

    var qualityColor: Color {
        avgQuality > 75 ? .green : avgQuality > 50 ? .yellow : .red
    }

    var debtColor: Color {
        sleepDebt < 2 ? .green : sleepDebt < 5 ? .yellow : .red
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Sleep Overview", systemImage: "moon.stars.fill")
                    .font(.headline)
                Spacer()
                Text("7-day avg")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: 14
            ) {
                SleepMetricTile(
                    icon: "clock.fill",
                    color: .indigo,
                    value: String(format: "%.1f", avgHours),
                    unit: "hrs/night",
                    label: "Avg Sleep",
                    target: "8.0 target"
                )
                SleepMetricTile(
                    icon: "star.fill",
                    color: qualityColor,
                    value: "\(Int(avgQuality))",
                    unit: "/ 100",
                    label: "Sleep Quality",
                    target: "70+ good"
                )
                SleepMetricTile(
                    icon: "battery.25",
                    color: debtColor,
                    value: String(format: "%.1f", sleepDebt),
                    unit: "hrs debt",
                    label: "Sleep Debt",
                    target: "< 2 ideal"
                )
                SleepMetricTile(
                    icon: "brain.head.profile",
                    color: .teal,
                    value: String(format: "%.0f", mindfulMins),
                    unit: "min",
                    label: "Mindful Today",
                    target: "10+ ideal"
                )
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct SleepMetricTile: View {
    var icon: String
    var color: Color
    var value: String
    var unit: String
    var label: String
    var target: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.title3)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(target)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(color.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Sleep Stage Chart

struct SleepStageChart: View {
    var samples: [SleepDay]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sleep Stages", systemImage: "waveform.path.ecg.rectangle")
                .font(.headline)

            Text("Last 7 nights — deep, REM, and core sleep breakdown")
                .font(.caption)
                .foregroundStyle(.secondary)

            Chart {
                ForEach(samples.prefix(7).reversed()) { day in
                    let label = shortDate(day.date)

                    BarMark(
                        x: .value("Date", label),
                        y: .value("Deep", day.deepMinutes / 60)
                    )
                    .foregroundStyle(Color.indigo)
                    .position(by: .value("Stage", "Deep"))

                    BarMark(
                        x: .value("Date", label),
                        y: .value("REM", day.remMinutes / 60)
                    )
                    .foregroundStyle(Color.purple)
                    .position(by: .value("Stage", "REM"))

                    BarMark(
                        x: .value("Date", label),
                        y: .value("Core", day.coreMinutes / 60)
                    )
                    .foregroundStyle(Color.blue.opacity(0.6))
                    .position(by: .value("Stage", "Core"))
                }
            }
            .frame(height: 160)
            .chartForegroundStyleScale([
                "Deep": Color.indigo,
                "REM":  Color.purple,
                "Core": Color.blue.opacity(0.6)
            ])
            .chartLegend(position: .bottom, alignment: .leading)

            HStack(spacing: 16) {
                LegendDot(color: .indigo,          label: "Deep (restorative)")
                LegendDot(color: .purple,          label: "REM (memory)")
                LegendDot(color: .blue.opacity(0.6), label: "Core")
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    func shortDate(_ date: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "M/d"
        return f.string(from: date)
    }
}

struct LegendDot: View {
    var color: Color
    var label: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Sleep Duration Chart

struct SleepDurationChart: View {
    var samples: [SleepDay]

    let targetHours = 8.0

    var data: [DailyDataPoint] {
        samples.prefix(14).reversed().enumerated().map {
            DailyDataPoint(day: $0.offset + 1, value: $0.element.totalHours)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sleep Duration", systemImage: "clock")
                .font(.headline)

            Chart(data) { point in
                BarMark(
                    x: .value("Day", point.day),
                    y: .value("Hours", point.value)
                )
                .foregroundStyle(
                    point.value >= targetHours ? Color.green.opacity(0.7)
                    : point.value >= 6         ? Color.yellow.opacity(0.7)
                                               : Color.red.opacity(0.7)
                )
                .cornerRadius(4)

                RuleMark(y: .value("Target", targetHours))
                    .foregroundStyle(Color.green.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .annotation(position: .trailing) {
                        Text("8h")
                            .font(.caption2)
                            .foregroundStyle(.green.opacity(0.7))
                    }
            }
            .frame(height: 130)
            .chartYScale(domain: 0...10)
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - No Sleep Data

struct NoSleepDataCard: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 36))
                .foregroundStyle(.indigo.opacity(0.5))
            Text("No sleep data yet")
                .font(.headline)
            Text("iPhone tracks sleep automatically when you charge it overnight. Make sure Sleep Focus or Bedtime is enabled in Health settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Mindfulness Card

struct MindfulnessCard: View {
    var values: [Double]

    var weekTotal: Double {
        values.prefix(7).reduce(0, +)
    }

    var data: [DailyDataPoint] {
        values.prefix(14).reversed().enumerated().map {
            DailyDataPoint(day: $0.offset + 1, value: $0.element)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mindfulness", systemImage: "brain")
                    .font(.headline)
                    .foregroundStyle(.teal)
                Spacer()
                Text("\(Int(weekTotal)) min this week")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if values.isEmpty || values.allSatisfy({ $0 == 0 }) {
                Text("No mindfulness sessions recorded. Try the Breathe app or any meditation app that writes to Apple Health.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Chart(data) { point in
                    BarMark(
                        x: .value("Day", point.day),
                        y: .value("Minutes", point.value)
                    )
                    .foregroundStyle(Color.teal.opacity(0.7))
                    .cornerRadius(4)
                }
                .frame(height: 100)
            }

            Text("Research links 10+ min/day of mindfulness with improved HRV and sleep quality.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .italic()
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Audio Exposure Card

struct AudioExposureCard: View {
    var values: [Double]

    var avgDB: Double {
        let v = values.prefix(7).filter { $0 > 0 }
        return v.isEmpty ? 0 : v.reduce(0,+) / Double(v.count)
    }

    var safetyLevel: String {
        if avgDB == 0     { return "No data" }
        if avgDB < 70     { return "Safe" }
        if avgDB < 80     { return "Moderate" }
        if avgDB < 90     { return "High" }
        return "Dangerous"
    }

    var safetyColor: Color {
        if avgDB == 0     { return .secondary }
        if avgDB < 70     { return .green }
        if avgDB < 80     { return .yellow }
        if avgDB < 90     { return .orange }
        return .red
    }

    var data: [DailyDataPoint] {
        values.prefix(14).reversed().enumerated().map {
            DailyDataPoint(day: $0.offset + 1, value: $0.element)
        }.filter { $0.value > 0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Audio Exposure", systemImage: "headphones")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Spacer()
                Text(safetyLevel)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(safetyColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(safetyColor.opacity(0.12))
                    .clipShape(Capsule())
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(avgDB > 0 ? "\(Int(avgDB)) dB" : "--")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(safetyColor)
                    Text("7-day average")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    ExposureBar(label: "Safe",      range: "< 70 dB", level: 0.33)
                    ExposureBar(label: "Moderate",  range: "70–80 dB", level: 0.66)
                    ExposureBar(label: "Dangerous", range: "> 85 dB", level: 1.0)
                }
            }

            if !data.isEmpty {
                Chart(data) { point in
                    LineMark(
                        x: .value("Day", point.day),
                        y: .value("dB", point.value)
                    )
                    .foregroundStyle(Color.orange)
                    RuleMark(y: .value("Safe", 80))
                        .foregroundStyle(.red.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3]))
                }
                .frame(height: 80)
                .chartYScale(domain: 50...100)
            }

            Text("WHO recommends keeping average exposure below 70 dB to protect long-term hearing.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .italic()
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct ExposureBar: View {
    var label: String
    var range: String
    var level: Double

    var color: Color {
        level < 0.4 ? .green : level < 0.7 ? .yellow : .red
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 60, alignment: .leading)
            Text(range)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Sleep Activity Correlation

struct SleepActivityCorrelationCard: View {
    var sleepSamples: [SleepDay]
    var stepValues: [Double]

    var correlationText: String {
        guard sleepSamples.count >= 5 && stepValues.count >= 5 else {
            return "Need more data to compute sleep-activity correlation."
        }

        // Pair up: steps on day N correlated with sleep quality night N-1
        let pairs = zip(sleepSamples.prefix(14), stepValues.dropFirst().prefix(14))
        let sleepScores = pairs.map { $0.0.qualityScore }
        let steps = pairs.map { $0.1 }

        let n = Double(min(sleepScores.count, steps.count))
        guard n >= 3 else { return "Not enough paired data yet." }

        let sm = sleepScores.reduce(0,+) / n
        let dm = steps.reduce(0,+) / n
        var num = 0.0, ds = 0.0, dd = 0.0
        for (s, d) in zip(sleepScores, steps) {
            num += (s - sm) * (d - dm)
            ds  += pow(s - sm, 2)
            dd  += pow(d - dm, 2)
        }
        let r = (ds > 0 && dd > 0) ? num / sqrt(ds * dd) : 0

        if r > 0.4 {
            return "Strong positive link detected (r=\(String(format: "%.2f", r))): better sleep quality is associated with higher next-day step counts in your data."
        } else if r > 0.2 {
            return "Moderate positive link (r=\(String(format: "%.2f", r))): nights with better sleep tend to precede more active days."
        } else if r < -0.2 {
            return "Interesting inverse pattern (r=\(String(format: "%.2f", r))): very active days may be followed by deeper, longer sleep."
        } else {
            return "No strong correlation detected yet between sleep quality and next-day activity (r=\(String(format: "%.2f", r))). More data will improve this analysis."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sleep ↔ Activity Link", systemImage: "arrow.triangle.branch")
                .font(.headline)
                .foregroundStyle(.purple)

            Text("Does your sleep quality predict next-day activity?")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(correlationText)
                .font(.subheadline)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            Text("Pearson correlation computed from your personal paired sleep/activity history.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .italic()
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
