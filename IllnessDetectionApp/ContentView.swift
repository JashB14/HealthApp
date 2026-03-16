import SwiftUI

struct ContentView: View {
    @StateObject private var healthManager = HealthManager()
    private let analyzer = HealthAnalyzer()

    var result: AnalysisResult {
        analyzer.analyze(manager: healthManager)
    }

    var body: some View {
        TabView {
            DashboardView(healthManager: healthManager)
                .tabItem {
                    Label("Today", systemImage: "heart.text.square.fill")
                }
            SleepView(healthManager: healthManager)
                .tabItem {
                    Label("Sleep", systemImage: "moon.stars.fill")
                }
            GoalsView(healthManager: healthManager)
                .tabItem {
                    Label("Goals", systemImage: "target")
                }
            PredictiveView(healthManager: healthManager)
                .tabItem {
                    Label("Predict", systemImage: "chart.line.uptrend.xyaxis")
                }
            IntelligenceView(healthManager: healthManager)
                .tabItem {
                    Label("Intel", systemImage: "brain.filled.head.profile")
                }
            AICoachView(healthManager: healthManager)
                .tabItem {
                    Label("Coach", systemImage: "sparkles")
                }
        }
        .onAppear {
            healthManager.requestAuthorization()
        }
    }
}
