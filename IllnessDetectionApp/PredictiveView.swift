//
//  PredictiveView.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//

import SwiftUI
import Charts

struct PredictiveView: View {
    @ObservedObject var healthManager: HealthManager
    private let analyzer  = HealthAnalyzer()
    private let predEngine = PredictiveEngine()
    private let patEngine  = PatternEngine()

    var result: AnalysisResult {
        analyzer.analyze(manager: healthManager)
    }

    var forecast: DayForecast {
        predEngine.forecastTomorrow(
            stepValues: healthManager.stepValues,
            exerciseValues: healthManager.exerciseMinuteValues
        )
    }

    var events: [HealthEvent] {
        predEngine.detectHealthEvents(
            stepValues: healthManager.stepValues,
            exerciseValues: healthManager.exerciseMinuteValues,
            steadinessValues: healthManager.walkingSteadinessValues
        )
    }

    var thresholds: PersonalThresholds {
        predEngine.computePersonalThresholds(
            stepValues: healthManager.stepValues,
            exerciseValues: healthManager.exerciseMinuteValues,
            steadinessValues: healthManager.walkingSteadinessValues
        )
    }

    var budget: BodyBudget {
        predEngine.computeBodyBudget(
            stepValues: healthManager.stepValues,
            exerciseValues: healthManager.exerciseMinuteValues,
            steadinessValues: healthManager.walkingSteadinessValues,
            thresholds: thresholds
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    TomorrowForecastCard(forecast: forecast)
                    BodyBudgetCard(budget: budget)
                    PersonalThresholdsCard(thresholds: thresholds, result: result)
                    if !events.isEmpty {
                        HealthTimelineCard(events: events)
                    }
                    StepForecastChart(
                        historical: healthManager.stepValues,
                        forecast: forecast
                    )
                }
                .padding()
            }
            .navigationTitle("Predictive")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

// MARK: - Tomorrow Forecast Card

struct TomorrowForecastCard: View {
    var forecast: DayForecast
    @State private var animate = false

    var confidencePct: Int { Int(forecast.confidence * 100) }
    var confidenceColor: Color {
        forecast.confidence > 0.7 ? .green :
        forecast.confidence > 0.4 ? .yellow : .orange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tomorrow's Forecast")
                        .font(.headline)
                    Text(tomorrowDateString())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(confidencePct)% confidence")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(confidenceColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(confidenceColor.opacity(0.12))
                    .clipShape(Capsule())
            }

            HStack(spacing: 0) {
                ForecastMetric(
                    icon: "figure.walk",
                    color: .orange,
                    value: "\(Int(forecast.predictedSteps))",
                    label: "predicted steps",
                    goal: "\(Int(forecast.recommendedGoal)) goal"
                )
                Divider().frame(height: 60)
                ForecastMetric(
                    icon: "flame.fill",
                    color: .red,
                    value: "\(Int(forecast.predictedExercise))",
                    label: "exercise min",
                    goal: "30 min goal"
                )
            }

            // Confidence bar
            VStack(alignment: .leading, spacing: 4) {
                Text("Model confidence")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.secondary.opacity(0.15))
                            .frame(height: 6)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(confidenceColor)
                            .frame(
                                width: animate ? geo.size.width * forecast.confidence : 0,
                                height: 6
                            )
                            .animation(.easeOut(duration: 1.0), value: animate)
                    }
                }
                .frame(height: 6)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(forecast.reasoning)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .onAppear { animate = true }
    }

    func tomorrowDateString() -> String {
        let d = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let f = DateFormatter(); f.dateFormat = "EEEE, MMM d"
        return f.string(from: d)
    }
}

struct ForecastMetric: View {
    var icon: String
    var color: Color
    var value: String
    var label: String
    var goal: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.title3)
            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(goal)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

// MARK: - Body Budget Card

struct BodyBudgetCard: View {
    var budget: BodyBudget
    @State private var animate = false

    var balanceColor: Color {
        switch budget.balance {
        case 30...100:  return .green
        case 0..<30:    return Color(red: 0.4, green: 0.8, blue: 0.4)
        case -30..<0:   return .orange
        default:        return .red
        }
    }

    var trendIcon: String {
        switch budget.trend {
        case "charging": return "arrow.up.circle.fill"
        case "draining": return "arrow.down.circle.fill"
        default:         return "minus.circle.fill"
        }
    }

    var trendColor: Color {
        switch budget.trend {
        case "charging": return .green
        case "draining": return .red
        default:         return .secondary
        }
    }

    var normalizedBalance: Double {
        (budget.balance + 100) / 200   // map -100…100 → 0…1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Body Budget", systemImage: "battery.100.bolt")
                    .font(.headline)
                Spacer()
                Image(systemName: trendIcon)
                    .foregroundStyle(trendColor)
                Text(budget.trend.capitalized)
                    .font(.caption)
                    .foregroundStyle(trendColor)
            }

            // Balance meter
            HStack(alignment: .center, spacing: 16) {
                // Gauge
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.1), lineWidth: 14)
                        .frame(width: 90, height: 90)
                    Circle()
                        .trim(from: 0, to: animate ? normalizedBalance : 0)
                        .stroke(
                            balanceColor,
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .frame(width: 90, height: 90)
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 1.2), value: animate)
                    VStack(spacing: 0) {
                        Text("\(Int(budget.balance))")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(balanceColor)
                        Text("/ 100")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    if !budget.deposits.isEmpty {
                        ForEach(budget.deposits) { entry in
                            BudgetEntryRow(entry: entry)
                        }
                    }
                    if !budget.withdrawals.isEmpty {
                        ForEach(budget.withdrawals) { entry in
                            BudgetEntryRow(entry: entry)
                        }
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                Text(budget.recommendation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .onAppear { animate = true }
    }
}

struct BudgetEntryRow: View {
    var entry: BudgetEntry

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: entry.isDeposit ? "plus.circle.fill" : "minus.circle.fill")
                .font(.caption2)
                .foregroundStyle(entry.isDeposit ? .green : .red)
            Text(entry.label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Text(String(format: "%+.0f", entry.isDeposit ? entry.amount : -entry.amount))
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(entry.isDeposit ? .green : .red)
        }
    }
}

// MARK: - Personal Thresholds Card

struct PersonalThresholdsCard: View {
    var thresholds: PersonalThresholds
    var result: AnalysisResult

    var stepPosition: Double {
        guard thresholds.stepHigh > thresholds.stepLow else { return 0.5 }
        return (result.todaySteps - thresholds.stepLow) /
               (thresholds.stepHigh - thresholds.stepLow)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Personal Thresholds", systemImage: "slider.horizontal.3")
                    .font(.headline)
                Spacer()
                Text("Adaptive")
                    .font(.caption2)
                    .foregroundStyle(.purple)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.purple.opacity(0.1))
                    .clipShape(Capsule())
            }

            Text("Your thresholds are calibrated to your personal history — not population averages.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ThresholdRow(
                label: "Steps",
                current: result.todaySteps,
                low: thresholds.stepLow,
                high: thresholds.stepHigh,
                adaptiveGoal: thresholds.adaptiveStepGoal,
                unit: "steps",
                color: .orange
            )

            ThresholdRow(
                label: "Exercise",
                current: result.todayExercise,
                low: thresholds.exerciseLow,
                high: thresholds.exerciseHigh,
                adaptiveGoal: thresholds.adaptiveExerciseGoal,
                unit: "min",
                color: .red
            )

            VStack(alignment: .leading, spacing: 4) {
                Text("Adaptive Goals")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                HStack(spacing: 16) {
                    Label(
                        "\(Int(thresholds.adaptiveStepGoal)) steps",
                        systemImage: "figure.walk"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                    Label(
                        "\(Int(thresholds.adaptiveExerciseGoal)) min",
                        systemImage: "flame.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.red)
                }
            }
            .padding(.top, 4)
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct ThresholdRow: View {
    var label: String
    var current: Double
    var low: Double
    var high: Double
    var adaptiveGoal: Double
    var unit: String
    var color: Color

    var clampedPosition: Double {
        guard high > low else { return 0.5 }
        return max(0, min(1, (current - low) / (high - low)))
    }

    var zone: String {
        if current < low        { return "Below normal" }
        else if current > high  { return "Above normal" }
        else                    { return "Normal range" }
    }

    var zoneColor: Color {
        if current < low        { return .orange }
        else if current > high  { return .green }
        else                    { return color }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Text(zone)
                    .font(.caption2)
                    .foregroundStyle(zoneColor)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    // Background track
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color.opacity(0.1))
                        .frame(height: 8)

                    // Normal range highlight
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color.opacity(0.25))
                        .frame(height: 8)

                    // Current position indicator
                    Circle()
                        .fill(zoneColor)
                        .frame(width: 14, height: 14)
                        .offset(
                            x: geo.size.width * clampedPosition - 7,
                            y: -3
                        )
                }
            }
            .frame(height: 14)

            HStack {
                Text("Low: \(Int(low)) \(unit)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(current)) \(unit) today")
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(zoneColor)
                Spacer()
                Text("High: \(Int(high)) \(unit)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Health Timeline

struct HealthTimelineCard: View {
    var events: [HealthEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Health Timeline", systemImage: "timeline.selection")
                .font(.headline)

            Text("Significant events detected in your 30-day history.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(events) { event in
                HealthEventRow(event: event)
                if event.id != events.last?.id { Divider() }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct HealthEventRow: View {
    var event: HealthEvent

    var eventColor: Color {
        switch event.type {
        case .highActivityDay:   return .green
        case .lowActivityDay:    return .orange
        case .recoveryPeriod:    return .blue
        case .consistencyStreak: return .red
        case .personalRecord:    return .yellow
        case .anomalyWindow:     return .red
        }
    }

    var dateString: String {
        if event.daysAgo == 0 { return "Today" }
        if event.daysAgo == 1 { return "Yesterday" }
        let f = DateFormatter(); f.dateFormat = "MMM d"
        return f.string(from: event.date)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: event.type.icon)
                .foregroundStyle(eventColor)
                .frame(width: 24, height: 24)
                .background(eventColor.opacity(0.1))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(event.type.label)
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Spacer()
                    Text(dateString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(event.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Step Forecast Chart

struct StepForecastChart: View {
    var historical: [Double]
    var forecast: DayForecast

    var chartData: [(day: Int, value: Double, isForecast: Bool)] {
        let hist = historical.prefix(14).reversed().enumerated().map {
            (day: $0.offset + 1, value: $0.element, isForecast: false)
        }
        let forecastPoint = (day: hist.count + 1,
                             value: forecast.predictedSteps,
                             isForecast: true)
        return hist + [forecastPoint]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Steps + Forecast", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.headline)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(Color.orange).frame(width: 8, height: 8)
                    Text("Actual")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Circle().fill(Color.purple).frame(width: 8, height: 8)
                    Text("Forecast")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Chart {
                ForEach(chartData, id: \.day) { point in
                    LineMark(
                        x: .value("Day", point.day),
                        y: .value("Steps", point.value)
                    )
                    .foregroundStyle(point.isForecast ? Color.purple : Color.orange)
                    .interpolationMethod(.catmullRom)

                    if point.isForecast {
                        PointMark(
                            x: .value("Day", point.day),
                            y: .value("Steps", point.value)
                        )
                        .foregroundStyle(Color.purple)
                        .symbolSize(60)

                        // Confidence interval band
                        AreaMark(
                            x: .value("Day", point.day),
                            yStart: .value("Low",
                                point.value * (1 - (1 - forecast.confidence) * 0.3)),
                            yEnd: .value("High",
                                point.value * (1 + (1 - forecast.confidence) * 0.3))
                        )
                        .foregroundStyle(Color.purple.opacity(0.1))
                    }
                }
            }
            .frame(height: 160)
            .chartXAxis {
                AxisMarks(values: .stride(by: 3)) { v in
                    AxisValueLabel {
                        if let d = v.as(Int.self) {
                            Text(d == chartData.count ? "Tmrw" : "D\(d)")
                                .font(.caption2)
                        }
                    }
                }
            }

            Text("Shaded area shows forecast confidence interval.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .italic()
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
