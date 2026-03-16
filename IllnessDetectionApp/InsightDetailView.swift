//
//  InsightDetialView.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//


import SwiftUI

struct InsightsDetailView: View {
    var result: AnalysisResult

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    // Method explanation — great for resume/portfolio
                    MethodologyCard()

                    // Signal breakdown
                    SignalBreakdownCard(result: result)

                    // All insights
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Personalized Insights", systemImage: "sparkles")
                            .font(.headline)
                            .padding(.horizontal)

                        ForEach(Array(result.insights.enumerated()), id: \.offset) { index, insight in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.white)
                                    .frame(width: 20, height: 20)
                                    .background(Color.accentColor)
                                    .clipShape(Circle())
                                Text(insight)
                                    .font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .navigationTitle("Insights")
        }
    }
}

struct MethodologyCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("How It Works", systemImage: "function")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                MethodRow(step: "1", text: "Reads resting HR and HRV from HealthKit via Apple Watch")
                MethodRow(step: "2", text: "Builds a weighted baseline using exponential decay (recent days weighted more)")
                MethodRow(step: "3", text: "Computes z-scores to normalize signals across your personal history")
                MethodRow(step: "4", text: "Combines scores (HRV 60%, HR 40%) into a composite anomaly score")
                MethodRow(step: "5", text: "Maps to Recovery Score (0–100) modeled after clinical wearable research")
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

struct MethodRow: View {
    var step: String
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(step)
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Color.secondary)
                .clipShape(Circle())
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct SignalBreakdownCard: View {
    var result: AnalysisResult

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Signal Breakdown", systemImage: "chart.bar.xaxis")
                .font(.headline)

            SignalRow(
                label: "Steps",
                current: result.todaySteps,
                baseline: result.baselineSteps,
                unit: "steps",
                color: .orange,
                weight: "35%"
            )
            Divider()
            SignalRow(
                label: "Exercise",
                current: result.todayExercise,
                baseline: result.baselineExercise,
                unit: "min",
                color: .red,
                weight: "35%"
            )
            Divider()
            SignalRow(
                label: "Steadiness",
                current: result.todaySteadiness * 100,
                baseline: result.baselineSteadiness * 100,
                unit: "%",
                color: .blue,
                weight: "30%"
            )
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

struct SignalRow: View {
    var label: String
    var current: Double
    var baseline: Double
    var unit: String
    var color: Color
    var weight: String

    var delta: Double { current - baseline }

    var deltaColor: Color {
        abs(delta) < 1 ? .secondary : (delta > 0 ? .red : .green)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Text("Model weight: \(weight)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(current)) \(unit)")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(color)
                Text("baseline \(Int(baseline))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            VStack {
                let sign = delta >= 0 ? "+" : ""
                Text("\(sign)\(Int(delta))")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(deltaColor)
            }
            .frame(width: 36)
        }
    }
}
