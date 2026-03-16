import SwiftUI
import Charts

struct TrendsView: View {
    @ObservedObject var healthManager: HealthManager

    var stepsData: [DailyDataPoint] {
        healthManager.stepValues.prefix(14).reversed().enumerated().map {
            DailyDataPoint(day: $0.offset + 1, value: $0.element)
        }
    }

    var exerciseData: [DailyDataPoint] {
        healthManager.exerciseMinuteValues.prefix(14).reversed().enumerated().map {
            DailyDataPoint(day: $0.offset + 1, value: $0.element)
        }
    }

    var steadinessData: [DailyDataPoint] {
        healthManager.walkingSteadinessValues.prefix(14).reversed().enumerated().map {
            DailyDataPoint(day: $0.offset + 1, value: $0.element * 100)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    TrendChartCard(
                        title: "Daily Steps",
                        subtitle: "14-day history",
                        unit: "steps",
                        data: stepsData,
                        color: .orange,
                        icon: "figure.walk"
                    )
                    TrendChartCard(
                        title: "Exercise Minutes",
                        subtitle: "14-day history",
                        unit: "min",
                        data: exerciseData,
                        color: .red,
                        icon: "flame.fill"
                    )
                    TrendChartCard(
                        title: "Walking Steadiness",
                        subtitle: "14-day history",
                        unit: "%",
                        data: steadinessData,
                        color: .blue,
                        icon: "figure.walk.motion"
                    )
                }
                .padding()
            }
            .navigationTitle("Trends")
        }
    }
}

// MARK: - Chart Card

struct TrendChartCard: View {
    var title: String
    var subtitle: String
    var unit: String
    var data: [DailyDataPoint]
    var color: Color
    var icon: String

    var average: Double {
        guard !data.isEmpty else { return 0 }
        return data.map(\.value).reduce(0, +) / Double(data.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(color)
                Spacer()
                Text("Avg: \(Int(average)) \(unit)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)

            if data.isEmpty {
                Text("No data yet — walk around and check back.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(data) { point in
                    LineMark(
                        x: .value("Day", point.day),
                        y: .value(unit, point.value)
                    )
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)

                    AreaMark(
                        x: .value("Day", point.day),
                        y: .value(unit, point.value)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [color.opacity(0.3), color.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    RuleMark(y: .value("Baseline", average))
                        .foregroundStyle(color.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                        .annotation(position: .trailing) {
                            Text("avg")
                                .font(.caption2)
                                .foregroundStyle(color.opacity(0.6))
                        }
                }
                .frame(height: 160)
                .chartXAxis {
                    AxisMarks(values: .stride(by: 3)) { value in
                        AxisValueLabel {
                            if let day = value.as(Int.self) {
                                Text("D\(day)")
                                    .font(.caption2)
                            }
                        }
                    }
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
