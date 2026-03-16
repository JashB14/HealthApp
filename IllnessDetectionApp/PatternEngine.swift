//
//  PatternEngine.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//

import Foundation

// MARK: - Weekly Pattern

struct WeeklyPattern {
    var dayAverages: [String: Double]   // "Mon": 8200
    var bestDay: String
    var worstDay: String
    var consistency: Double             // 0–1
}

// MARK: - Streak

struct ActivityStreak {
    var currentStepStreak: Int
    var currentExerciseStreak: Int
    var longestStepStreak: Int
    var stepGoalHitToday: Bool
    var exerciseGoalHitToday: Bool
    var last7DaysStepGoals: [Bool]      // true = hit goal
    var last7DaysExerciseGoals: [Bool]
}

// MARK: - Correlation

struct SignalCorrelation {
    var signal1: String
    var signal2: String
    var coefficient: Double             // -1 to 1
    var interpretation: String
}

// MARK: - Morning Brief

struct MorningBrief {
    var greeting: String
    var todayOutlook: String
    var actionableAdvice: String
    var bestTimeToExercise: String
}

// MARK: - Pattern Engine

class PatternEngine {

    let stepGoal: Double    = 8000
    let exerciseGoal: Double = 30   // minutes

    // MARK: - Weekly Patterns

    func analyzeWeeklyPatterns(
        values: [Double],
        referenceDate: Date = Date()
    ) -> WeeklyPattern {
        let calendar = Calendar.current
        let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

        var daySums:   [Int: Double] = [:]
        var dayCounts: [Int: Int]    = [:]

        for (i, value) in values.enumerated() {
            let date = calendar.date(byAdding: .day, value: -i, to: referenceDate)!
            let weekday = calendar.component(.weekday, from: date) - 1  // 0 = Sun
            daySums[weekday,   default: 0] += value
            dayCounts[weekday, default: 0] += 1
        }

        var dayAverages: [String: Double] = [:]
        for (day, sum) in daySums {
            let count = dayCounts[day] ?? 1
            dayAverages[dayNames[day]] = sum / Double(count)
        }

        let best  = dayAverages.max(by: { $0.value < $1.value })?.key ?? "Mon"
        let worst = dayAverages.min(by: { $0.value < $1.value })?.key ?? "Sun"

        // Consistency = how low is the coefficient of variation
        let allValues = Array(dayAverages.values)
        let mean = allValues.reduce(0, +) / Double(allValues.count)
        let std  = standardDeviation(allValues)
        let cv   = mean > 0 ? std / mean : 1.0
        let consistency = max(0, min(1, 1 - cv))

        return WeeklyPattern(
            dayAverages: dayAverages,
            bestDay: best,
            worstDay: worst,
            consistency: consistency
        )
    }

    // MARK: - Streaks

    func calculateStreaks(
        stepValues: [Double],
        exerciseValues: [Double]
    ) -> ActivityStreak {
        // Values are newest-first (index 0 = today)
        func streak(_ values: [Double], goal: Double) -> Int {
            var count = 0
            for v in values {
                if v >= goal { count += 1 } else { break }
            }
            return count
        }

        func longestStreak(_ values: [Double], goal: Double) -> Int {
            var current = 0, best = 0
            for v in values.reversed() {
                if v >= goal { current += 1; best = max(best, current) }
                else { current = 0 }
            }
            return best
        }

        func last7Goals(_ values: [Double], goal: Double) -> [Bool] {
            Array(values.prefix(7).map { $0 >= goal })
        }

        return ActivityStreak(
            currentStepStreak:     streak(stepValues, goal: stepGoal),
            currentExerciseStreak: streak(exerciseValues, goal: exerciseGoal),
            longestStepStreak:     longestStreak(stepValues, goal: stepGoal),
            stepGoalHitToday:      (stepValues.first ?? 0) >= stepGoal,
            exerciseGoalHitToday:  (exerciseValues.first ?? 0) >= exerciseGoal,
            last7DaysStepGoals:    last7Goals(stepValues, goal: stepGoal),
            last7DaysExerciseGoals: last7Goals(exerciseValues, goal: exerciseGoal)
        )
    }

    // MARK: - Correlations

    func findCorrelations(
        steps: [Double],
        exercise: [Double],
        steadiness: [Double],
        speed: [Double]
    ) -> [SignalCorrelation] {
        var correlations: [SignalCorrelation] = []
        let minLen = [steps, exercise, steadiness, speed]
            .map(\.count).min() ?? 0
        guard minLen >= 5 else { return [] }

        let n = min(minLen, 30)

        let pairs: [(String, [Double], String, [Double])] = [
            ("Steps", Array(steps.prefix(n)),
             "Steadiness", Array(steadiness.prefix(n))),
            ("Steps", Array(steps.prefix(n)),
             "Walk Speed", Array(speed.prefix(n))),
            ("Exercise", Array(exercise.prefix(n)),
             "Steadiness", Array(steadiness.prefix(n)))
        ]

        for (name1, v1, name2, v2) in pairs {
            let r = pearsonCorrelation(v1, v2)
            if abs(r) > 0.25 {
                let interp = interpretCorrelation(
                    r: r, signal1: name1, signal2: name2
                )
                correlations.append(SignalCorrelation(
                    signal1: name1,
                    signal2: name2,
                    coefficient: r,
                    interpretation: interp
                ))
            }
        }

        return correlations.sorted { abs($0.coefficient) > abs($1.coefficient) }
    }

    // MARK: - Morning Brief

    func generateMorningBrief(
        result: AnalysisResult,
        streak: ActivityStreak,
        pattern: WeeklyPattern
    ) -> MorningBrief {
        let hour = Calendar.current.component(.hour, from: Date())
        let greeting: String
        switch hour {
        case 5..<12:  greeting = "Good morning"
        case 12..<17: greeting = "Good afternoon"
        case 17..<21: greeting = "Good evening"
        default:      greeting = "Hey"
        }

        let outlook: String
        switch result.recoveryScore {
        case 75...100:
            outlook = "Your activity levels are strong. Today looks like a great day to push yourself."
        case 50...74:
            outlook = "You're in good shape. A moderate workout or long walk would serve you well today."
        case 30...49:
            outlook = "Activity has been below your baseline recently. Even a 20-minute walk will help."
        default:
            outlook = "Your metrics are low today. Focus on light movement and building back gradually."
        }

        let advice: String
        if streak.currentStepStreak >= 3 {
            advice = "You're on a \(streak.currentStepStreak)-day step streak — keep it going."
        } else if !streak.stepGoalHitToday && result.todaySteps > 0 {
            let remaining = Int(8000 - result.todaySteps)
            advice = "You need \(remaining) more steps to hit your daily goal."
        } else if streak.exerciseGoalHitToday {
            advice = "Exercise goal already hit today. Great work."
        } else {
            advice = "Aim for \(Int(exerciseGoal)) minutes of exercise today to maintain your streak."
        }

        let bestTime: String
        let todayName = dayName(from: Date())
        if pattern.bestDay == todayName {
            bestTime = "Today is historically your most active day — take advantage of it."
        } else if pattern.worstDay == todayName {
            bestTime = "Today tends to be your least active day. Set a reminder to move this afternoon."
        } else {
            bestTime = "Mid-morning or late afternoon tend to be optimal windows for activity."
        }

        return MorningBrief(
            greeting: greeting,
            todayOutlook: outlook,
            actionableAdvice: advice,
            bestTimeToExercise: bestTime
        )
    }

    // MARK: - Helpers

    func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0 }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.map { pow($0 - mean, 2) }.reduce(0, +) / Double(values.count)
        return sqrt(variance)
    }

    func pearsonCorrelation(_ x: [Double], _ y: [Double]) -> Double {
        guard x.count == y.count, x.count > 1 else { return 0 }
        let n  = Double(x.count)
        let mx = x.reduce(0, +) / n
        let my = y.reduce(0, +) / n
        let num = zip(x, y).map { ($0 - mx) * ($1 - my) }.reduce(0, +)
        let dx  = x.map { pow($0 - mx, 2) }.reduce(0, +)
        let dy  = y.map { pow($0 - my, 2) }.reduce(0, +)
        let den = sqrt(dx * dy)
        return den > 0 ? num / den : 0
    }

    func interpretCorrelation(r: Double, signal1: String, signal2: String) -> String {
        let strength = abs(r) > 0.6 ? "strongly" : "moderately"
        let direction = r > 0 ? "increases with" : "decreases when"
        return "\(signal2) \(strength) \(direction) higher \(signal1)."
    }

    func dayName(from date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f.string(from: date)
    }

    // MARK: - Step Progress Today

    func stepProgress(todaySteps: Double) -> Double {
        min(todaySteps / stepGoal, 1.0)
    }

    func exerciseProgress(todayMinutes: Double) -> Double {
        min(todayMinutes / exerciseGoal, 1.0)
    }
}
