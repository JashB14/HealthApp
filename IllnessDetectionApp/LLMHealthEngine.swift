import Foundation
import Combine

// MARK: - LLM Generated Content Types

struct HealthNarrative {
    var morningBriefing: String
    var anomalyExplanation: String?
    var longitudinalStory: String
    var isLoading: Bool
    var lastUpdated: Date?
}

struct DataQuery {
    var question: String
    var answer: String
    var dataContext: String
    var timestamp: Date = Date()
}

// MARK: - LLM Health Engine

class LLMHealthEngine: ObservableObject {
    @Published var narrative: HealthNarrative = HealthNarrative(
        morningBriefing: "",
        anomalyExplanation: nil,
        longitudinalStory: "",
        isLoading: false,
        lastUpdated: nil
    )
    @Published var recentQueries: [DataQuery] = []
    @Published var isGeneratingNarrative = false
    @Published var isAnsweringQuery      = false

    private let apiKey = "AIzaSyCtTjMt6E6qJA4ndJ2DM4nmOG-ou1jpjTE"
    private let apiURL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

    // MARK: - Token limits per call type
    // Raised significantly to prevent mid-sentence cutoffs

    private let briefingTokens     = 1024
    private let storyTokens        = 1024
    private let anomalyTokens      = 512
    private let queryTokens        = 512

    // MARK: - Build Data Context
    // Kept lean to leave token budget for the actual response

    func buildDataContext(
        manager: HealthManager,
        result: AnalysisResult,
        streak: ActivityStreak,
        pattern: WeeklyPattern,
        correlations: [SignalCorrelation]
    ) -> String {
        let calendar = Calendar.current

        let last7Steps = Array(manager.stepValues.prefix(7))
        let prev7Steps = Array(manager.stepValues.dropFirst(7).prefix(7))
        let last7Avg   = last7Steps.isEmpty ? 0 : last7Steps.reduce(0,+) / Double(last7Steps.count)
        let prev7Avg   = prev7Steps.isEmpty ? 0 : prev7Steps.reduce(0,+) / Double(prev7Steps.count)
        let weekChange = prev7Avg > 0 ? ((last7Avg - prev7Avg) / prev7Avg) * 100 : 0

        let last7Ex    = Array(manager.exerciseMinuteValues.prefix(7))
        let prev7Ex    = Array(manager.exerciseMinuteValues.dropFirst(7).prefix(7))
        let last7ExAvg = last7Ex.isEmpty ? 0 : last7Ex.reduce(0,+) / Double(last7Ex.count)
        let prev7ExAvg = prev7Ex.isEmpty ? 0 : prev7Ex.reduce(0,+) / Double(prev7Ex.count)
        let exWeekChange = prev7ExAvg > 0 ? ((last7ExAvg - prev7ExAvg) / prev7ExAvg) * 100 : 0

        let last7Steady = Array(manager.walkingSteadinessValues.prefix(7))
        let steadyAvg   = last7Steady.isEmpty ? 0
            : last7Steady.reduce(0,+) / Double(last7Steady.count)

        // Limit history to 7 days to keep context lean
        let stepHistory = manager.stepValues.prefix(7).enumerated().map { i, v in
            let d = calendar.date(byAdding: .day, value: -i, to: Date())!
            let f = DateFormatter(); f.dateFormat = "EEE d"
            return "\(f.string(from: d)): \(Int(v)) steps"
        }.joined(separator: ", ")

        let exHistory = manager.exerciseMinuteValues.prefix(7).enumerated().map { i, v in
            let d = calendar.date(byAdding: .day, value: -i, to: Date())!
            let f = DateFormatter(); f.dateFormat = "EEE d"
            return "\(f.string(from: d)): \(Int(v))min"
        }.joined(separator: ", ")

        let corrText = correlations.isEmpty ? "Insufficient data."
            : correlations.prefix(2).map {
                "\($0.signal1)↔\($0.signal2) r=\(String(format: "%.2f", $0.coefficient))"
              }.joined(separator: ", ")

        let sleepText: String
        if !manager.sleepSamples.isEmpty {
            let recent    = manager.sleepSamples.prefix(7)
            let avgH      = recent.map(\.totalHours).reduce(0,+) / Double(recent.count)
            let avgQ      = recent.map(\.qualityScore).reduce(0,+) / Double(recent.count)
            let last      = manager.sleepSamples.first
            let debt      = recent.reduce(0) { $0 + max(0, 8 - $1.totalHours) }
            sleepText = "Avg \(String(format: "%.1f", avgH))h/night, quality \(Int(avgQ))/100. Last night: \(String(format: "%.1f", last?.totalHours ?? 0))h (deep \(Int(last?.deepMinutes ?? 0))min, REM \(Int(last?.remMinutes ?? 0))min). Sleep debt: \(String(format: "%.1f", debt))h."
        } else {
            sleepText = "No sleep data."
        }

        return """
        DATE: \(Date().formatted(date: .abbreviated, time: .omitted))

        TODAY: \(Int(result.todaySteps)) steps | \(String(format: "%.1f", result.todayDistance/1000))km | \(Int(result.todayExercise))min exercise | \(Int(result.todayFlights)) flights | steadiness \(Int(result.todaySteadiness*100))% | asymmetry \(Int(result.todayAsymmetry*100))% | speed \(String(format: "%.1f", result.todayWalkSpeed*3.6))km/h

        BASELINES (30d weighted): \(Int(result.baselineSteps)) steps/day | \(Int(result.baselineExercise))min exercise | \(Int(result.baselineSteadiness*100))% steadiness

        WEEK CHANGE: steps \(weekChange > 0 ? "+" : "")\(String(format: "%.0f", weekChange))% | exercise \(exWeekChange > 0 ? "+" : "")\(String(format: "%.0f", exWeekChange))%

        SCORE: \(result.recoveryScore)/100 (\(result.readinessLabel)) | anomaly \(String(format: "%.2f", result.anomalyScore)) | risk \(result.riskLevel.label) | confidence \(Int(result.confidenceLevel*100))%

        TRENDS: steps \(result.stepsTrend.label) | exercise \(result.exerciseTrend.label) | steadiness \(result.steadinessTrend.label)

        STREAKS: step streak \(streak.currentStepStreak)d | exercise streak \(streak.currentExerciseStreak)d | longest \(streak.longestStepStreak)d | goal today \(streak.stepGoalHitToday ? "✓" : "✗")
        Last 7d goals: \(streak.last7DaysStepGoals.map { $0 ? "✓" : "✗" }.joined(separator: ""))

        PATTERN: best day \(pattern.bestDay) | worst \(pattern.worstDay) | consistency \(Int(pattern.consistency*100))%

        CORRELATIONS: \(corrText)

        STEP HISTORY (7d): \(stepHistory)
        EXERCISE HISTORY (7d): \(exHistory)

        SLEEP: \(sleepText)
        MINDFULNESS: \(Int(manager.mindfulMinuteValues.first ?? 0))min today
        RESPIRATORY: \(String(format: "%.1f", result.respiratoryRate)) breaths/min
        AUDIO EXPOSURE: \(Int(result.avgAudioExposure)) dB avg
        """
    }

    // MARK: - Morning Briefing

    func generateMorningBriefing(
        manager: HealthManager,
        result: AnalysisResult,
        streak: ActivityStreak,
        pattern: WeeklyPattern,
        correlations: [SignalCorrelation]
    ) {
        isGeneratingNarrative = true
        let context = buildDataContext(
            manager: manager, result: result,
            streak: streak, pattern: pattern, correlations: correlations
        )

        let prompt = """
        Write exactly 3 sentences. Complete every sentence fully before stopping. Never stop mid-sentence or mid-word. Each sentence must end with a period before you write the next one.

        Sentence 1: Most important finding with a specific number from the data.
        Sentence 2: Second key signal or trend with a specific number.
        Sentence 3: One clear actionable recommendation for today.

        You must write all 3 complete sentences. Do not truncate.
        
        DATA:
        \(context)
        """

        callGemini(prompt: prompt, maxTokens: briefingTokens) { [weak self] response in
            DispatchQueue.main.async {
                self?.narrative.morningBriefing = self?.ensureComplete(response) ?? response
                self?.narrative.lastUpdated = Date()
                self?.isGeneratingNarrative = false
                if result.anomalyScore > 1.5 {
                    self?.generateAnomalyExplanation(
                        manager: manager, result: result, context: context
                    )
                }
            }
        }
    }

    // MARK: - Anomaly Explanation

    func generateAnomalyExplanation(
        manager: HealthManager,
        result: AnalysisResult,
        context: String
    ) {
        let prompt = """
        Write exactly 2 complete sentences about this health anomaly. Do not stop mid-sentence.

        Sentence 1: What the anomaly indicates — mention the specific signal and its value (steps delta: \(Int(result.stepsDelta)), steadiness: \(Int(result.todaySteadiness*100))%, anomaly score: \(String(format: "%.2f", result.anomalyScore))).
        Sentence 2: What to watch over the next 24–48 hours.

        Clinical tone, plain text, no markdown. End with a period.

        DATA:
        \(context)
        """

        callGemini(prompt: prompt, maxTokens: anomalyTokens) { [weak self] response in
            DispatchQueue.main.async {
                self?.narrative.anomalyExplanation = self?.ensureComplete(response) ?? response
            }
        }
    }

    // MARK: - Longitudinal Story

    func generateLongitudinalStory(
        manager: HealthManager,
        result: AnalysisResult,
        streak: ActivityStreak,
        pattern: WeeklyPattern,
        correlations: [SignalCorrelation]
    ) {
        let context = buildDataContext(
            manager: manager, result: result,
            streak: streak, pattern: pattern, correlations: correlations
        )

        let prompt = """
        Write exactly 4 sentences. Complete every sentence before moving to the next. Never stop mid-sentence.

        Sentence 1: Overall activity trend this month with a specific number.
        Sentence 2: Weekly pattern or consistency observation with data.
        Sentence 3: Notable correlation, sleep pattern, or steadiness finding.
        Sentence 4: Forward-looking insight for next month.

        You must write all 4 sentences completely. Each ends with a period.

        Sports scientist tone, plain prose, no bullets, no markdown. Each sentence must end with a period.

        DATA:
        \(context)
        """

        callGemini(prompt: prompt, maxTokens: storyTokens) { [weak self] response in
            DispatchQueue.main.async {
                self?.narrative.longitudinalStory = self?.ensureComplete(response) ?? response
            }
        }
    }

    // MARK: - Answer Query

    func answerQuery(
        question: String,
        manager: HealthManager,
        result: AnalysisResult,
        streak: ActivityStreak,
        pattern: WeeklyPattern,
        correlations: [SignalCorrelation]
    ) {
        isAnsweringQuery = true
        let context = buildDataContext(
            manager: manager, result: result,
            streak: streak, pattern: pattern, correlations: correlations
        )

        let prompt = """
        Answer this question in 2 complete sentences. Write both sentences fully. Do not stop mid-sentence.

        Question: "\(question)"

        Rules: Answer only from the data. Reference actual values. End with a period. Plain text, no markdown.

        DATA:
        \(context)
        """

        callGemini(prompt: prompt, maxTokens: queryTokens) { [weak self] answer in
            DispatchQueue.main.async {
                let completed = self?.ensureComplete(answer) ?? answer
                let query = DataQuery(
                    question: question,
                    answer: completed,
                    dataContext: context
                )
                self?.recentQueries.insert(query, at: 0)
                if (self?.recentQueries.count ?? 0) > 10 {
                    self?.recentQueries = Array(self!.recentQueries.prefix(10))
                }
                self?.isAnsweringQuery = false
            }
        }
    }

    // MARK: - Ensure Complete
    // If the response was cut off mid-sentence, trim to last complete sentence

    private func ensureComplete(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return text }

        // If it ends with sentence-ending punctuation, it's complete
        let endings: [Character] = [".", "!", "?"]
        if let last = trimmed.last, endings.contains(last) {
            return trimmed
        }

        // Find the last complete sentence
        var lastEnd = trimmed.startIndex
        var i = trimmed.startIndex
        while i < trimmed.endIndex {
            let char = trimmed[i]
            if endings.contains(char) {
                lastEnd = trimmed.index(after: i)
            }
            i = trimmed.index(after: i)
        }

        if lastEnd > trimmed.startIndex {
            return String(trimmed[..<lastEnd])
        }

        // No complete sentence found — return as-is
        return trimmed
    }

    // MARK: - Core Gemini Call

    private func callGemini(
        prompt: String,
        maxTokens: Int,
        completion: @escaping (String) -> Void
    ) {
        let body: [String: Any] = [
            "contents": [
                ["role": "user", "parts": [["text": prompt]]]
            ],
            "generationConfig": [
                "maxOutputTokens": maxTokens,
                "temperature": 0.3,
                "candidateCount": 1
            ]
        ]

        let fullURL = "\(apiURL)?key=\(apiKey)"
        guard let url = URL(string: fullURL),
              let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
            completion("Unable to generate analysis.")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = bodyData
        request.timeoutInterval = 30

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion("Network error: \(error.localizedDescription)")
                return
            }

            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion("Unable to parse response.")
                return
            }

            // Check for API error
            if let errorObj = json["error"] as? [String: Any],
               let msg = errorObj["message"] as? String {
                completion("API error: \(msg)")
                return
            }

            guard let candidates = json["candidates"] as? [[String: Any]],
                  let first = candidates.first,
                  let content = first["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let text = parts.first?["text"] as? String else {
                completion("Analysis unavailable.")
                return
            }

            completion(text)
        }.resume()
    }
}
