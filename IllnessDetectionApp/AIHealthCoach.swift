import SwiftUI
import Combine

// MARK: - Data Models

struct ChatMessage: Identifiable {
    let id = UUID()
    let role: MessageRole
    var content: String
    let timestamp: Date = Date()

    enum MessageRole {
        case user, assistant
    }
}

struct SuggestedPrompt: Identifiable {
    let id = UUID()
    let icon: String
    let text: String
}

// MARK: - Gemini AI Coach Service

class AICoachService: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isLoading = false

    private let apiKey = "AIzaSyCtTjMt6E6qJA4ndJ2DM4nmOG-ou1jpjTE"
    private let apiURL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

    func buildSystemPrompt(result: AnalysisResult) -> String {
        let engine   = PatternEngine()
        let distKm   = String(format: "%.2f", result.todayDistance / 1000)
        let speedKmh = String(format: "%.1f", result.todayWalkSpeed * 3.6)
        let steadPct = "\(Int(result.todaySteadiness * 100))%"
        let asymPct  = "\(Int(result.todayAsymmetry * 100))%"
        let stepPct  = Int(engine.stepProgress(todaySteps: result.todaySteps) * 100)
        let exPct    = Int(engine.exerciseProgress(todayMinutes: result.todayExercise) * 100)

        return """
        You are an elite personal health coach embedded in a health monitoring app. \
        You have access to the user's real activity data from their iPhone via HealthKit.

        TODAY'S DATA:
        - Steps: \(Int(result.todaySteps)) (\(stepPct)% of 8,000 goal, 30-day baseline: \(Int(result.baselineSteps)))
        - Walking Distance: \(distKm) km
        - Exercise Minutes: \(Int(result.todayExercise)) min (\(exPct)% of 30-min goal, baseline: \(Int(result.baselineExercise)) min)
        - Flights Climbed: \(Int(result.todayFlights))
        - Walking Steadiness: \(steadPct) (baseline: \(Int(result.baselineSteadiness * 100))%)
        - Walking Asymmetry: \(asymPct) (lower = more balanced)
        - Walking Speed: \(speedKmh) km/h
        - Activity Score: \(result.recoveryScore)/100 (\(result.readinessLabel))
        - ML Anomaly Score: \(String(format: "%.2f", result.anomalyScore))
        - Steps Trend (14d): \(result.stepsTrend.label)
        - Exercise Trend (14d): \(result.exerciseTrend.label)
        - Model Confidence: \(Int(result.confidenceLevel * 100))%

        METHODOLOGY:
        Exponential decay weighted baselines over 30 days, z-score normalization, \
        linear regression trend detection, Pearson correlation across signals, \
        and streak tracking against daily step (8k) and exercise (30 min) goals.

        YOUR ROLE:
        - Give specific advice grounded in the numbers above
        - Reference actual values — never give generic health tips
        - Be concise and direct — no filler phrases
        - Use exercise science and biomechanics knowledge
        - Never diagnose medical conditions
        - Plain text only — no markdown
        - Under 200 words unless the question genuinely needs more
        """
        
        // Add this to the bottom of buildSystemPrompt inside AICoachService:
    }
    
    func sendMessage(_ userText: String, result: AnalysisResult) {
        let userMsg = ChatMessage(role: .user, content: userText)
        messages.append(userMsg)
        isLoading = true

        var contents: [[String: Any]] = []

        let history = messages.dropLast()
        for msg in history {
            let role = msg.role == .user ? "user" : "model"
            contents.append([
                "role": role,
                "parts": [["text": msg.content]]
            ])
        }

        contents.append([
            "role": "user",
            "parts": [["text": userText]]
        ])

        let body: [String: Any] = [
            "system_instruction": [
                "parts": [["text": buildSystemPrompt(result: result)]]
            ],
            "contents": contents,
            "generationConfig": [
                "maxOutputTokens": 1024,
                "temperature": 0.7
            ]
        ]

        let fullURL = "\(apiURL)?key=\(apiKey)"
        guard let url = URL(string: fullURL),
              let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
            isLoading = false
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = bodyData

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.isLoading = false

                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let candidates = json["candidates"] as? [[String: Any]],
                      let first = candidates.first,
                      let content = first["content"] as? [String: Any],
                      let parts = content["parts"] as? [[String: Any]],
                      let text = parts.first?["text"] as? String else {

                    var errorDetail = "Check your API key at aistudio.google.com"
                    if let data = data,
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let error = json["error"] as? [String: Any],
                       let msg = error["message"] as? String {
                        errorDetail = msg
                    }
                    self?.messages.append(ChatMessage(
                        role: .assistant,
                        content: "Couldn't get a response. \(errorDetail)"
                    ))
                    return
                }

                self?.messages.append(ChatMessage(role: .assistant, content: text))
            }
        }.resume()
    }

    func clearHistory() {
        messages = []
    }
}

// MARK: - Main View

struct AICoachView: View {
    @ObservedObject var healthManager: HealthManager
    @StateObject private var coach = AICoachService()
    @State private var inputText = ""
    @State private var showingSuggestions = true
    @FocusState private var inputFocused: Bool

    private let analyzer = HealthAnalyzer()

    var result: AnalysisResult {
        analyzer.analyze(manager: healthManager)  // ← updated
    }

    let suggestedPrompts: [SuggestedPrompt] = [
        SuggestedPrompt(icon: "figure.run",                text: "Should I work out today?"),
        SuggestedPrompt(icon: "target",                    text: "Will I hit my step goal?"),
        SuggestedPrompt(icon: "flame.fill",                text: "How is my exercise streak?"),
        SuggestedPrompt(icon: "calendar.badge.checkmark",  text: "What's my best day to be active?"),
        SuggestedPrompt(icon: "waveform.path.ecg",         text: "What does my steadiness mean?"),
        SuggestedPrompt(icon: "chart.line.uptrend.xyaxis", text: "Explain my weekly pattern")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {

                            if coach.messages.isEmpty {
                                WelcomeCoachCard(result: result)
                                    .padding(.horizontal)
                                    .padding(.top, 16)
                            }

                            if coach.messages.isEmpty && showingSuggestions {
                                SuggestedPromptsGrid(
                                    prompts: suggestedPrompts,
                                    onSelect: { prompt in
                                        showingSuggestions = false
                                        sendMessage(prompt.text)
                                    }
                                )
                                .padding(.horizontal)
                            }

                            ForEach(coach.messages) { message in
                                MessageBubble(message: message)
                                    .padding(.horizontal)
                                    .id(message.id)
                            }

                            if coach.isLoading {
                                HStack(spacing: 6) {
                                    TypingIndicator()
                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .id("loading")
                            }
                        }
                        .padding(.bottom, 12)
                    }
                    .onChange(of: coach.messages.count) { _, _ in
                        if let last = coach.messages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                    .onChange(of: coach.isLoading) { _, loading in
                        if loading {
                            withAnimation { proxy.scrollTo("loading", anchor: .bottom) }
                        }
                    }
                }

                Divider()

                HStack(spacing: 12) {
                    TextField("Ask your health coach...", text: $inputText, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.secondary.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .focused($inputFocused)
                        .onSubmit { sendMessage(inputText) }

                    Button { sendMessage(inputText) } label: {
                        Image(systemName:
                            inputText.trimmingCharacters(in: .whitespaces).isEmpty || coach.isLoading
                            ? "arrow.up.circle" : "arrow.up.circle.fill"
                        )
                        .font(.system(size: 30))
                        .foregroundStyle(
                            inputText.trimmingCharacters(in: .whitespaces).isEmpty || coach.isLoading
                            ? Color.secondary : Color.accentColor
                        )
                    }
                    .disabled(
                        inputText.trimmingCharacters(in: .whitespaces).isEmpty || coach.isLoading
                    )
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
            .navigationTitle("AI Health Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !coach.messages.isEmpty {
                        Button("Clear") {
                            withAnimation {
                                coach.clearHistory()
                                showingSuggestions = true
                            }
                        }
                        .font(.caption)
                    }
                }
            }
        }
    }

    private func sendMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        inputText = ""
        showingSuggestions = false
        inputFocused = false
        coach.sendMessage(trimmed, result: result)
    }
}

// MARK: - Welcome Card

struct WelcomeCoachCard: View {
    var result: AnalysisResult

    var statusColor: Color {
        switch result.recoveryScore {
        case 75...100: return .green
        case 50...74:  return Color(red: 0.4, green: 0.8, blue: 0.4)
        case 30...49:  return .yellow
        case 15...29:  return .orange
        default:       return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "brain.head.profile.fill")
                    .font(.title2)
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Health Coach")
                        .font(.headline)
                    Text("Powered by Google Gemini")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(result.recoveryScore)")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(statusColor)
                    Text("activity")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            Text("I have access to your live activity data from your iPhone. Ask me anything about your steps, exercise, gait, or how to improve your daily movement.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                QuickStat(
                    label: "Steps",
                    value: result.todaySteps > 0 ? "\(Int(result.todaySteps))" : "--",
                    unit: "today",
                    color: .orange
                )
                QuickStat(
                    label: "Exercise",
                    value: result.todayExercise > 0 ? "\(Int(result.todayExercise))" : "--",
                    unit: "min",
                    color: .red
                )
                QuickStat(
                    label: "Score",
                    value: "\(result.recoveryScore)",
                    unit: "/100",
                    color: statusColor
                )
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct QuickStat: View {
    var label: String
    var value: String
    var unit: String
    var color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(alignment: .lastTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Suggested Prompts

struct SuggestedPromptsGrid: View {
    var prompts: [SuggestedPrompt]
    var onSelect: (SuggestedPrompt) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Suggested")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: 10
            ) {
                ForEach(prompts) { prompt in
                    Button { onSelect(prompt) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: prompt.icon)
                                .font(.caption)
                            Text(prompt.text)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    var message: ChatMessage
    var isUser: Bool { message.role == .user }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isUser { Spacer(minLength: 60) }

            if !isUser {
                Image(systemName: "brain.head.profile.fill")
                    .font(.caption)
                    .foregroundStyle(.purple)
                    .frame(width: 28, height: 28)
                    .background(Color.purple.opacity(0.1))
                    .clipShape(Circle())
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
                Text(message.content)
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(isUser ? Color.accentColor : Color.secondary.opacity(0.12))
                    .foregroundStyle(isUser ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                Text(message.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }

            if !isUser { Spacer(minLength: 60) }
        }
    }
}

// MARK: - Typing Indicator

struct TypingIndicator: View {
    @State private var animating = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "brain.head.profile.fill")
                .font(.caption)
                .foregroundStyle(.purple)
                .frame(width: 28, height: 28)
                .background(Color.purple.opacity(0.1))
                .clipShape(Circle())

            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)
                        .offset(y: animating ? -4 : 0)
                        .animation(
                            .easeInOut(duration: 0.4)
                            .repeatForever()
                            .delay(Double(i) * 0.15),
                            value: animating
                        )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
        .onAppear { animating = true }
    }
}
