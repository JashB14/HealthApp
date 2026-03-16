//
//  GoalsView.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//

import SwiftUI
import Charts

struct GoalsView: View {
    @ObservedObject var healthManager: HealthManager
    private let analyzer = HealthAnalyzer()
    private let engine   = PatternEngine()

    var result: AnalysisResult {
        analyzer.analyze(manager: healthManager)
    }

    var streak: ActivityStreak {
        engine.calculateStreaks(
            stepValues: healthManager.stepValues,
            exerciseValues: healthManager.exerciseMinuteValues
        )
    }

    var weeklyPattern: WeeklyPattern {
        engine.analyzeWeeklyPatterns(values: healthManager.stepValues)
    }

    var correlations: [SignalCorrelation] {
        engine.findCorrelations(
            steps: healthManager.stepValues,
            exercise: healthManager.exerciseMinuteValues,
            steadiness: healthManager.walkingSteadinessValues,
            speed: healthManager.walkingSpeedValues
        )
    }

    var brief: MorningBrief {
        engine.generateMorningBrief(
            result: result,
            streak: streak,
            pattern: weeklyPattern
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    // Morning Brief
                    MorningBriefCard(brief: brief)

                    // Goals Progress
                    GoalProgressCard(result: result, streak: streak, engine: engine)

                    // 7-Day Goal History
                    WeekGoalHistoryCard(streak: streak)

                    // Weekly Pattern Heatmap
                    WeeklyPatternCard(pattern: weeklyPattern)

                    // Correlations
                    if !correlations.isEmpty {
                        CorrelationsCard(correlations: correlations)
                    }
                }
                .padding()
            }
            .navigationTitle("Goals & Patterns")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

// MARK: - Morning Brief Card

struct MorningBriefCard: View {
    var brief: MorningBrief

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(brief.greeting)
                        .font(.title2)
                        .fontWeight(.bold)
                    Text(Date(), style: .date)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "sun.max.fill")
                    .font(.title)
                    .foregroundStyle(.yellow)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                BriefRow(icon: "figure.walk.circle.fill",
                         color: .blue,   text: brief.todayOutlook)
                BriefRow(icon: "target",
                         color: .orange, text: brief.actionableAdvice)
                BriefRow(icon: "clock.fill",
                         color: .purple, text: brief.bestTimeToExercise)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct BriefRow: View {
    var icon: String
    var color: Color
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 20)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Goal Progress Card

struct GoalProgressCard: View {
    var result: AnalysisResult
    var streak: ActivityStreak
    var engine: PatternEngine

    @State private var animateRings = false

    var stepProgress: Double {
        engine.stepProgress(todaySteps: result.todaySteps)
    }

    var exerciseProgress: Double {
        engine.exerciseProgress(todayMinutes: result.todayExercise)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Today's Goals")
                .font(.headline)

            HStack(spacing: 24) {
                // Steps ring
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .stroke(Color.orange.opacity(0.15), lineWidth: 12)
                            .frame(width: 90, height: 90)
                        Circle()
                            .trim(from: 0, to: animateRings ? stepProgress : 0)
                            .stroke(
                                Color.orange,
                                style: StrokeStyle(lineWidth: 12, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 1.0), value: animateRings)
                        VStack(spacing: 0) {
                            Text("\(Int(stepProgress * 100))%")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.orange)
                        }
                    }
                    Text("Steps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(Int(result.todaySteps)) / 8k")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if streak.currentStepStreak > 0 {
                        Label("\(streak.currentStepStreak)d", systemImage: "flame.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
                .frame(maxWidth: .infinity)

                // Exercise ring
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .stroke(Color.red.opacity(0.15), lineWidth: 12)
                            .frame(width: 90, height: 90)
                        Circle()
                            .trim(from: 0, to: animateRings ? exerciseProgress : 0)
                            .stroke(
                                Color.red,
                                style: StrokeStyle(lineWidth: 12, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(
                                .easeOut(duration: 1.0).delay(0.15),
                                value: animateRings
                            )
                        VStack(spacing: 0) {
                            Text("\(Int(exerciseProgress * 100))%")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.red)
                        }
                    }
                    Text("Exercise")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(Int(result.todayExercise)) / 30 min")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if streak.currentExerciseStreak > 0 {
                        Label("\(streak.currentExerciseStreak)d", systemImage: "flame.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity)

                // Steadiness indicator
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .stroke(Color.blue.opacity(0.15), lineWidth: 12)
                            .frame(width: 90, height: 90)
                        Circle()
                            .trim(from: 0,
                                  to: animateRings ? result.todaySteadiness : 0)
                            .stroke(
                                Color.blue,
                                style: StrokeStyle(lineWidth: 12, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(
                                .easeOut(duration: 1.0).delay(0.3),
                                value: animateRings
                            )
                        VStack(spacing: 0) {
                            Text("\(Int(result.todaySteadiness * 100))%")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.blue)
                        }
                    }
                    Text("Steadiness")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Gait quality")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(" ")
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .onAppear { animateRings = true }
    }
}

// MARK: - 7-Day Goal History

struct WeekGoalHistoryCard: View {
    var streak: ActivityStreak

    let dayLabels = ["6d", "5d", "4d", "3d", "2d", "1d", "Today"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Last 7 Days")
                .font(.headline)

            VStack(spacing: 10) {
                GoalHistoryRow(
                    label: "Steps",
                    icon: "figure.walk",
                    color: .orange,
                    goals: streak.last7DaysStepGoals,
                    dayLabels: dayLabels
                )
                GoalHistoryRow(
                    label: "Exercise",
                    icon: "flame.fill",
                    color: .red,
                    goals: streak.last7DaysExerciseGoals,
                    dayLabels: dayLabels
                )
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct GoalHistoryRow: View {
    var label: String
    var icon: String
    var color: Color
    var goals: [Bool]
    var dayLabels: [String]

    var hitCount: Int { goals.filter { $0 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(label, systemImage: icon)
                    .font(.subheadline)
                    .foregroundStyle(color)
                Spacer()
                Text("\(hitCount)/\(goals.count) days")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach(Array(goals.reversed().enumerated()), id: \.offset) { i, hit in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(hit ? color : color.opacity(0.15))
                            .frame(height: 28)
                        if i < dayLabels.count {
                            Text(dayLabels[i])
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - Weekly Pattern Heatmap

struct WeeklyPatternCard: View {
    var pattern: WeeklyPattern

    let orderedDays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var maxValue: Double {
        pattern.dayAverages.values.max() ?? 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Weekly Activity Pattern")
                    .font(.headline)
                Spacer()
                Text("\(Int(pattern.consistency * 100))% consistent")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Average steps by day of week")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach(orderedDays, id: \.self) { day in
                    let value = pattern.dayAverages[day] ?? 0
                    let ratio = maxValue > 0 ? value / maxValue : 0
                    let isBest  = day == pattern.bestDay
                    let isWorst = day == pattern.worstDay

                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.orange.opacity(0.1))
                                .frame(height: 60)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    isBest  ? Color.green :
                                    isWorst ? Color.red.opacity(0.7) :
                                              Color.orange
                                )
                                .frame(height: max(4, 60 * ratio))
                        }
                        Text(day)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        if isBest {
                            Image(systemName: "star.fill")
                                .font(.system(size: 8))
                                .foregroundStyle(.green)
                        } else if isWorst {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 8))
                                .foregroundStyle(.red)
                        } else {
                            Text(" ")
                                .font(.system(size: 8))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 16) {
                Label("Best: \(pattern.bestDay)", systemImage: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                Label("Lowest: \(pattern.worstDay)", systemImage: "arrow.down")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Correlations Card

struct CorrelationsCard: View {
    var correlations: [SignalCorrelation]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Signal Correlations", systemImage: "arrow.triangle.branch")
                    .font(.headline)
                Spacer()
                Text("ML detected")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.purple.opacity(0.1))
                    .clipShape(Capsule())
            }

            Text("Relationships detected across your 30-day history.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(correlations, id: \.signal1) { corr in
                CorrelationRow(correlation: corr)
                if corr.signal1 != correlations.last?.signal1 {
                    Divider()
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct CorrelationRow: View {
    var correlation: SignalCorrelation

    var barColor: Color {
        correlation.coefficient > 0 ? .green : .red
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(correlation.signal1) ↔ \(correlation.signal2)")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Text(String(format: "r = %.2f", correlation.coefficient))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(barColor)
            }

            GeometryReader { geo in
                ZStack(alignment: correlation.coefficient > 0 ? .leading : .trailing) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.secondary.opacity(0.1))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(barColor)
                        .frame(
                            width: geo.size.width * abs(correlation.coefficient),
                            height: 6
                        )
                }
            }
            .frame(height: 6)

            Text(correlation.interpretation)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
