import SwiftUI
import Charts

struct DashboardView: View {
    @ObservedObject var healthManager: HealthManager
    private let analyzer = HealthAnalyzer()

    var result: AnalysisResult {
        analyzer.analyze(manager: healthManager)
    }

    var recoveryColor: Color {
        switch result.recoveryScore {
        case 75...100: return .green
        case 50...74:  return Color(red: 0.4, green: 0.8, blue: 0.4)
        case 30...49:  return .yellow
        case 15...29:  return .orange
        default:       return .red
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    RecoveryRingCard(
                        score: result.recoveryScore,
                        label: result.readinessLabel,
                        color: recoveryColor,
                        confidence: result.confidenceLevel
                    )
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        SignalCard(
                            title: "Steps",
                            value: result.todaySteps > 0 ? "\(Int(result.todaySteps))" : "--",
                            unit: "today",
                            delta: result.stepsDelta,
                            trend: result.stepsTrend,
                            icon: "figure.walk",
                            color: .orange,
                            higherIsBetter: true
                        )
                        SignalCard(
                            title: "Distance",
                            value: result.todayDistance > 0
                                ? String(format: "%.1f", result.todayDistance / 1000)
                                : "--",
                            unit: "km",
                            delta: 0,
                            trend: result.stepsTrend,
                            icon: "map",
                            color: .teal,
                            higherIsBetter: true
                        )
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        SignalCard(
                            title: "Exercise",
                            value: result.todayExercise > 0 ? "\(Int(result.todayExercise))" : "--",
                            unit: "min",
                            delta: result.exerciseDelta,
                            trend: result.exerciseTrend,
                            icon: "flame.fill",
                            color: .red,
                            higherIsBetter: true
                        )
                        SignalCard(
                            title: "Flights",
                            value: result.todayFlights > 0 ? "\(Int(result.todayFlights))" : "--",
                            unit: "climbed",
                            delta: 0,
                            trend: .stable,
                            icon: "arrow.up.stairs",
                            color: .purple,
                            higherIsBetter: true
                        )
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        SignalCard(
                            title: "Steadiness",
                            value: result.todaySteadiness > 0
                                ? "\(Int(result.todaySteadiness * 100))"
                                : "--",
                            unit: "%",
                            delta: 0,
                            trend: result.steadinessTrend,
                            icon: "figure.walk.motion",
                            color: .blue,
                            higherIsBetter: true
                        )
                        SignalCard(
                            title: "Walk Speed",
                            value: result.todayWalkSpeed > 0
                                ? String(format: "%.1f", result.todayWalkSpeed * 3.6)
                                : "--",
                            unit: "km/h",
                            delta: 0,
                            trend: .stable,
                            icon: "speedometer",
                            color: .green,
                            higherIsBetter: true
                        )
                    }
                    AnomalyScoreCard(score: result.anomalyScore, riskLevel: result.riskLevel)
                    InsightsCard(insights: result.insights)
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .navigationTitle("Health Monitor")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        healthManager.fetchAll()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }
}

// MARK: - Recovery Ring

struct RecoveryRingCard: View {
    var score: Int
    var label: String
    var color: Color
    var confidence: Double
    @State private var animatedScore: Double = 0

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.15), lineWidth: 16)
                    .frame(width: 140, height: 140)
                Circle()
                    .trim(from: 0, to: animatedScore / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .frame(width: 140, height: 140)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 1.2), value: animatedScore)
                VStack(spacing: 2) {
                    Text("\(score)")
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                    Text("/ 100")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 4) {
                Text(label)
                    .font(.title3)
                    .fontWeight(.semibold)
                Text("Activity Score")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Model Confidence")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(confidence * 100))%")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.secondary.opacity(0.2))
                            .frame(height: 4)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(color)
                            .frame(width: geo.size.width * confidence, height: 4)
                            .animation(.easeOut(duration: 1.0), value: confidence)
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(24)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .onAppear { animatedScore = Double(score) }
        .onChange(of: score) { _, newVal in animatedScore = Double(newVal) }
    }
}

// MARK: - Signal Card

struct SignalCard: View {
    var title: String
    var value: String
    var unit: String
    var delta: Double
    var trend: TrendDirection
    var icon: String
    var color: Color
    var higherIsBetter: Bool

    var deltaColor: Color {
        if abs(delta) < 0.5 { return .secondary }
        return (delta > 0) == higherIsBetter ? .green : .red
    }

    var deltaText: String {
        if abs(delta) < 0.5 { return "On baseline" }
        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(Int(delta))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(trend.symbol)
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(deltaColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(value)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(deltaText)
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(deltaColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(deltaColor.opacity(0.12))
                .clipShape(Capsule())
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Anomaly Score Card

struct AnomalyScoreCard: View {
    var score: Double
    var riskLevel: RiskLevel

    var barColor: Color {
        switch riskLevel {
        case .normal:     return .green
        case .mildStress: return .yellow
        case .elevated:   return .red
        case .noData:     return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("ML Anomaly Score", systemImage: "brain")
                    .font(.headline)
                Spacer()
                Text(riskLevel.label)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(barColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(barColor.opacity(0.15))
                    .clipShape(Capsule())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.secondary.opacity(0.15))
                        .frame(height: 10)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(barColor)
                        .frame(
                            width: min(geo.size.width * (score / 3.0), geo.size.width),
                            height: 10
                        )
                        .animation(.easeOut(duration: 0.8), value: score)
                }
            }
            .frame(height: 10)
            HStack {
                Text("Score: \(String(format: "%.2f", score))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Threshold: 1.5")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Weighted z-score: steps (35%) + exercise (35%) + steadiness (30%) vs your 30-day baseline.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .italic()
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Insights Card

struct InsightsCard: View {
    var insights: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("AI Insights", systemImage: "sparkles")
                .font(.headline)
            ForEach(insights, id: \.self) { insight in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(Color.accentColor.opacity(0.6))
                        .frame(width: 6, height: 6)
                        .padding(.top, 6)
                    Text(insight)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
