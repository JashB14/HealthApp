//
//  IntelligenceView.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//

import SwiftUI
import Combine

struct IntelligenceView: View {
    @ObservedObject var healthManager: HealthManager
    @StateObject private var llmEngine = LLMHealthEngine()

    private let analyzer = HealthAnalyzer()
    private let patternEngine = PatternEngine()

    @State private var queryText = ""
    @State private var hasGenerated = false
    @FocusState private var queryFocused: Bool

    var result: AnalysisResult {
        analyzer.analyze(manager: healthManager)
    }

    var streak: ActivityStreak {
        patternEngine.calculateStreaks(
            stepValues: healthManager.stepValues,
            exerciseValues: healthManager.exerciseMinuteValues
        )
    }

    var pattern: WeeklyPattern {
        patternEngine.analyzeWeeklyPatterns(values: healthManager.stepValues)
    }

    var correlations: [SignalCorrelation] {
        patternEngine.findCorrelations(
            steps: healthManager.stepValues,
            exercise: healthManager.exerciseMinuteValues,
            steadiness: healthManager.walkingSteadinessValues,
            speed: healthManager.walkingSpeedValues
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    // — Generate button or narratives
                    if !hasGenerated {
                        GeneratePromptCard {
                            hasGenerated = true
                            generateAll()
                        }
                    }

                    // — Morning Briefing
                    NarrativeCard(
                        title: "Health Briefing",
                        subtitle: "AI analysis of your data",
                        icon: "doc.text.magnifyingglass",
                        iconColor: .blue,
                        content: llmEngine.narrative.morningBriefing,
                        isLoading: llmEngine.isGeneratingNarrative,
                        lastUpdated: llmEngine.narrative.lastUpdated,
                        onRefresh: {
                            generateMorningBriefing()
                        }
                    )

                    // — Anomaly Explanation (only shown when anomaly detected)
                    if let anomalyText = llmEngine.narrative.anomalyExplanation,
                       !anomalyText.isEmpty {
                        AnomalyCard(explanation: anomalyText, score: result.anomalyScore)
                    }

                    // — Longitudinal Story
                    NarrativeCard(
                        title: "Your 30-Day Story",
                        subtitle: "Longitudinal pattern analysis",
                        icon: "calendar.badge.clock",
                        iconColor: .purple,
                        content: llmEngine.narrative.longitudinalStory,
                        isLoading: llmEngine.narrative.longitudinalStory.isEmpty && hasGenerated,
                        lastUpdated: nil,
                        onRefresh: {
                            generateLongitudinalStory()
                        }
                    )

                    // — Ask Your Data
                    AskYourDataCard(
                        queryText: $queryText,
                        queryFocused: $queryFocused,
                        isLoading: llmEngine.isAnsweringQuery,
                        recentQueries: llmEngine.recentQueries,
                        onSubmit: {
                            submitQuery()
                        }
                    )
                }
                .padding()
            }
            .navigationTitle("Health Intelligence")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        hasGenerated = true
                        generateAll()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func generateAll() {
        generateMorningBriefing()
        generateLongitudinalStory()
    }

    private func generateMorningBriefing() {
        llmEngine.generateMorningBriefing(
            manager: healthManager,
            result: result,
            streak: streak,
            pattern: pattern,
            correlations: correlations
        )
    }

    private func generateLongitudinalStory() {
        llmEngine.generateLongitudinalStory(
            manager: healthManager,
            result: result,
            streak: streak,
            pattern: pattern,
            correlations: correlations
        )
    }

    private func submitQuery() {
        let trimmed = queryText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        queryText = ""
        queryFocused = false
        llmEngine.answerQuery(
            question: trimmed,
            manager: healthManager,
            result: result,
            streak: streak,
            pattern: pattern,
            correlations: correlations
        )
    }
}

// MARK: - Generate Prompt Card

struct GeneratePromptCard: View {
    var onGenerate: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "brain.filled.head.profile")
                .font(.system(size: 44))
                .foregroundStyle(.purple)

            VStack(spacing: 6) {
                Text("Health Intelligence")
                    .font(.title3)
                    .fontWeight(.bold)
                Text("LLM-powered analysis of your complete health history. Generates a clinical briefing, detects anomalies, and builds your longitudinal health narrative.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                onGenerate()
            } label: {
                Label("Generate Analysis", systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(
                            colors: [.purple, .blue],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(24)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Narrative Card

struct NarrativeCard: View {
    var title: String
    var subtitle: String
    var icon: String
    var iconColor: Color
    var content: String
    var isLoading: Bool
    var lastUpdated: Date?
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(iconColor)
                Spacer()
                Button {
                    onRefresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)

            if isLoading {
                LLMLoadingView()
            } else if content.isEmpty {
                Text("Tap refresh to generate analysis.")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .italic()
            } else {
                Text(content)
                    .font(.body)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let updated = lastUpdated {
                Text("Generated \(updated, style: .relative) ago")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Anomaly Card

struct AnomalyCard: View {
    var explanation: String
    var score: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Anomaly Detected", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Spacer()
                Text("Score: \(String(format: "%.2f", score))")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.15))
                    .clipShape(Capsule())
            }

            Text(explanation)
                .font(.body)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            Text("This is not a medical diagnosis. Consult a healthcare provider for medical concerns.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .italic()
        }
        .padding()
        .background(Color.orange.opacity(0.06))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Ask Your Data Card

struct AskYourDataCard: View {
    @Binding var queryText: String
    var queryFocused: FocusState<Bool>.Binding
    var isLoading: Bool
    var recentQueries: [DataQuery]
    var onSubmit: () -> Void

    let exampleQueries = [
        "What was my best week this month?",
        "Am I more active on weekdays?",
        "Has my steadiness improved?",
        "What day do I exercise most?"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Ask Your Data", systemImage: "magnifyingglass.circle.fill")
                .font(.headline)
                .foregroundStyle(.green)

            Text("Ask anything about your health history. The AI answers only from your real data.")
                .font(.caption)
                .foregroundStyle(.secondary)

            // Query input
            HStack(spacing: 10) {
                TextField("e.g. What was my best week?", text: $queryText)
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .focused(queryFocused)
                    .onSubmit { onSubmit() }

                Button { onSubmit() } label: {
                    Image(systemName: isLoading ? "hourglass" : "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(
                            queryText.trimmingCharacters(in: .whitespaces).isEmpty
                            ? Color.secondary : Color.green
                        )
                }
                .disabled(
                    queryText.trimmingCharacters(in: .whitespaces).isEmpty || isLoading
                )
            }

            // Example queries
            if recentQueries.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(exampleQueries, id: \.self) { q in
                            Button {
                                queryText = q
                                onSubmit()
                            } label: {
                                Text(q)
                                    .font(.caption)
                                    .foregroundStyle(.green)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color.green.opacity(0.08))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }

            // Loading
            if isLoading {
                LLMLoadingView()
            }

            // Recent Q&A
            if !recentQueries.isEmpty {
                VStack(spacing: 12) {
                    ForEach(recentQueries.prefix(5), id: \.timestamp) { query in
                        QueryAnswerRow(query: query)
                    }
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct QueryAnswerRow: View {
    var query: DataQuery

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "person.circle.fill")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Text(query.question)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "brain.head.profile.fill")
                    .foregroundStyle(.green)
                    .font(.caption)
                Text(query.answer)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(query.timestamp, style: .relative)
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Divider()
        }
    }
}

// MARK: - LLM Loading View

struct LLMLoadingView: View {
    @State private var phase = 0
    let phrases = [
        "Reading your data...",
        "Analyzing patterns...",
        "Writing analysis...",
        "Almost done..."
    ]
    let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .scaleEffect(0.8)
            Text(phrases[phase % phrases.count])
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .animation(.easeInOut, value: phase)
        }
        .onReceive(timer) { _ in
            phase += 1
        }
    }
}
