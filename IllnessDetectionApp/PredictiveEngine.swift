//
//  PredictiveEngine.swift
//  IllnessDetectionApp
//
//  Created by Jash Bhalani on 3/15/26.
//

import Foundation

// MARK: - Prediction Models

struct DayForecast {
    var predictedSteps: Double
    var predictedExercise: Double
    var confidence: Double          // 0–1
    var reasoning: String
    var recommendedGoal: Double     // adaptive goal for tomorrow
}

struct HealthEvent: Identifiable {
    var id = UUID()
    var date: Date
    var type: HealthEventType
    var magnitude: Double           // how significant 0–1
    var description: String
    var daysAgo: Int
}

enum HealthEventType {
    case highActivityDay
    case lowActivityDay
    case recoveryPeriod
    case consistencyStreak
    case personalRecord
    case anomalyWindow

    var icon: String {
        switch self {
        case .highActivityDay:   return "bolt.fill"
        case .lowActivityDay:    return "tortoise.fill"
        case .recoveryPeriod:    return "bed.double.fill"
        case .consistencyStreak: return "flame.fill"
        case .personalRecord:    return "trophy.fill"
        case .anomalyWindow:     return "exclamationmark.triangle.fill"
        }
    }

    var color: String {
        switch self {
        case .highActivityDay:   return "green"
        case .lowActivityDay:    return "orange"
        case .recoveryPeriod:    return "blue"
        case .consistencyStreak: return "red"
        case .personalRecord:    return "yellow"
        case .anomalyWindow:     return "red"
        }
    }

    var label: String {
        switch self {
        case .highActivityDay:   return "High Activity"
        case .lowActivityDay:    return "Low Activity"
        case .recoveryPeriod:    return "Recovery Period"
        case .consistencyStreak: return "Streak"
        case .personalRecord:    return "Personal Record"
        case .anomalyWindow:     return "Anomaly Window"
        }
    }
}

struct PersonalThresholds {
    var stepLow: Double             // bottom 20th percentile
    var stepHigh: Double            // top 20th percentile
    var exerciseLow: Double
    var exerciseHigh: Double
    var steadinessLow: Double
    var adaptiveStepGoal: Double    // personalized goal based on history
    var adaptiveExerciseGoal: Double
}

struct BodyBudget {
    var balance: Double             // -100 to +100
    var trend: String               // "charging" | "draining" | "stable"
    var withdrawals: [BudgetEntry]
    var deposits: [BudgetEntry]
    var recommendation: String
}

struct BudgetEntry: Identifiable {
    var id = UUID()
    var label: String
    var amount: Double
    var isDeposit: Bool
}

// MARK: - Predictive Engine

class PredictiveEngine {

    // MARK: - Tomorrow Forecast
    // Uses day-of-week seasonality + recent trend + exponential smoothing

    func forecastTomorrow(
        stepValues: [Double],
        exerciseValues: [Double]
    ) -> DayForecast {
        guard stepValues.count >= 7 else {
            return DayForecast(
                predictedSteps: 8000,
                predictedExercise: 30,
                confidence: 0.1,
                reasoning: "Not enough data for a reliable forecast yet.",
                recommendedGoal: 8000
            )
        }

        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let tomorrowWeekday = Calendar.current.component(.weekday, from: tomorrow)

        // Day-of-week average (seasonal component)
        let dowAvg = dayOfWeekAverage(
            values: stepValues,
            targetWeekday: tomorrowWeekday
        )

        // Recent trend (last 7 days slope)
        let recentSlope = linearSlope(Array(stepValues.prefix(7)).reversed())

        // Exponential smoothing forecast
        let alpha = 0.3
        var smoothed = stepValues.last ?? 0
        for v in stepValues.prefix(14).reversed() {
            smoothed = alpha * v + (1 - alpha) * smoothed
        }

        // Combine: 40% seasonal + 40% smoothed + 20% trend
        let trendAdj = recentSlope * 1   // 1-day ahead
        let combined = (dowAvg * 0.4) + (smoothed * 0.4) + (trendAdj * 0.2 + smoothed * 0.2)

        // Confidence based on data quantity and consistency
        let std = standardDeviation(Array(stepValues.prefix(14)))
        let mean = stepValues.prefix(14).reduce(0,+) / Double(min(stepValues.count, 14))
        let cv = mean > 0 ? std / mean : 1.0
        let confidence = max(0.3, min(0.9, 1.0 - cv))

        // Exercise forecast (simpler — use recent average)
        let exRecent = exerciseValues.prefix(7).reduce(0,+) / Double(min(exerciseValues.count, 7))

        // Adaptive goal — slightly above recent average to encourage growth
        let adaptiveGoal = min(combined * 1.05, mean * 1.1)

        // Reasoning
        let dayName = dayOfWeekName(weekday: tomorrowWeekday)
        let reasoning: String
        if dowAvg > mean * 1.1 {
            reasoning = "\(dayName)s are historically your stronger days — forecast is above your average."
        } else if dowAvg < mean * 0.9 {
            reasoning = "\(dayName)s tend to be quieter for you — forecast reflects that pattern."
        } else if recentSlope > 200 {
            reasoning = "Your recent trend is upward — forecast reflects improving momentum."
        } else if recentSlope < -200 {
            reasoning = "Activity has been declining recently — forecast accounts for that dip."
        } else {
            reasoning = "Forecast based on your recent activity pattern and typical \(dayName) behavior."
        }

        return DayForecast(
            predictedSteps: max(0, combined),
            predictedExercise: max(0, exRecent),
            confidence: confidence,
            reasoning: reasoning,
            recommendedGoal: max(5000, adaptiveGoal)
        )
    }

    // MARK: - Health Event Detection

    func detectHealthEvents(
        stepValues: [Double],
        exerciseValues: [Double],
        steadinessValues: [Double]
    ) -> [HealthEvent] {
        guard stepValues.count >= 7 else { return [] }

        var events: [HealthEvent] = []
        let mean = stepValues.reduce(0,+) / Double(stepValues.count)
        let std  = standardDeviation(stepValues)
        let maxSteps = stepValues.max() ?? 0

        for (i, steps) in stepValues.prefix(30).enumerated() {
            let date = Calendar.current.date(byAdding: .day, value: -i, to: Date())!

            // Personal record
            if steps == maxSteps && steps > mean * 1.3 && i > 0 {
                events.append(HealthEvent(
                    date: date,
                    type: .personalRecord,
                    magnitude: 1.0,
                    description: "\(Int(steps)) steps — your highest recorded day",
                    daysAgo: i
                ))
                continue
            }

            // High activity day (> 1.5 std above mean)
            if steps > mean + 1.5 * std {
                events.append(HealthEvent(
                    date: date,
                    type: .highActivityDay,
                    magnitude: min(1.0, (steps - mean) / (3 * std)),
                    description: "\(Int(steps)) steps — \(Int((steps/mean - 1) * 100))% above baseline",
                    daysAgo: i
                ))
            }

            // Low activity day (> 1.5 std below mean)
            else if steps < mean - 1.5 * std && mean > 2000 {
                events.append(HealthEvent(
                    date: date,
                    type: .lowActivityDay,
                    magnitude: min(1.0, (mean - steps) / (3 * std)),
                    description: "\(Int(steps)) steps — \(Int((1 - steps/mean) * 100))% below baseline",
                    daysAgo: i
                ))
            }
        }

        // Detect 5+ day consistency streak
        var streakLen = 0
        var streakStart = 0
        for (i, steps) in stepValues.prefix(30).enumerated() {
            let goalMet = steps >= 7000
            if goalMet {
                streakLen += 1
                if streakLen == 5 {
                    let date = Calendar.current.date(byAdding: .day, value: -(i - 4), to: Date())!
                    events.append(HealthEvent(
                        date: date,
                        type: .consistencyStreak,
                        magnitude: min(1.0, Double(streakLen) / 14.0),
                        description: "\(streakLen)+ day step goal streak detected",
                        daysAgo: i - 4
                    ))
                    streakStart = i
                }
            } else {
                streakLen = 0
            }
        }

        // Detect recovery window (3+ consecutive low days after high day)
        for i in 1..<min(stepValues.count - 3, 28) {
            let prev = stepValues[i-1]
            let next3 = Array(stepValues[i..<min(i+3, stepValues.count)])
            let next3Avg = next3.reduce(0,+) / Double(next3.count)
            if prev > mean * 1.2 && next3Avg < mean * 0.75 {
                let date = Calendar.current.date(byAdding: .day, value: -i, to: Date())!
                events.append(HealthEvent(
                    date: date,
                    type: .recoveryPeriod,
                    magnitude: 0.6,
                    description: "Recovery window after high activity — avg \(Int(next3Avg)) steps/day",
                    daysAgo: i
                ))
            }
        }

        return events
            .sorted { $0.magnitude > $1.magnitude }
            .prefix(8)
            .map { $0 }
    }

    // MARK: - Personal Thresholds

    func computePersonalThresholds(
        stepValues: [Double],
        exerciseValues: [Double],
        steadinessValues: [Double]
    ) -> PersonalThresholds {
        func percentile(_ values: [Double], _ p: Double) -> Double {
            guard !values.isEmpty else { return 0 }
            let sorted = values.sorted()
            let index  = Int(Double(sorted.count - 1) * p)
            return sorted[index]
        }

        let stepMean = stepValues.isEmpty ? 8000
            : stepValues.reduce(0,+) / Double(stepValues.count)

        // Adaptive goal: 10% above recent weighted average, capped sensibly
        let recent7  = Array(stepValues.prefix(7))
        let recentAvg = recent7.isEmpty ? stepMean
            : recent7.reduce(0,+) / Double(recent7.count)
        let adaptiveStep = min(max(recentAvg * 1.1, 6000), 15000)

        let exMean = exerciseValues.isEmpty ? 30
            : exerciseValues.reduce(0,+) / Double(exerciseValues.count)
        let adaptiveEx = min(max(exMean * 1.05, 20), 90)

        return PersonalThresholds(
            stepLow:              percentile(stepValues, 0.2),
            stepHigh:             percentile(stepValues, 0.8),
            exerciseLow:          percentile(exerciseValues, 0.2),
            exerciseHigh:         percentile(exerciseValues, 0.8),
            steadinessLow:        percentile(steadinessValues, 0.2),
            adaptiveStepGoal:     adaptiveStep,
            adaptiveExerciseGoal: adaptiveEx
        )
    }

    // MARK: - Body Budget

    func computeBodyBudget(
        stepValues: [Double],
        exerciseValues: [Double],
        steadinessValues: [Double],
        thresholds: PersonalThresholds
    ) -> BodyBudget {
        var deposits:   [BudgetEntry] = []
        var withdrawals: [BudgetEntry] = []
        var balance: Double = 50   // start neutral

        // Last 7 days contributions
        let recentSteps    = Array(stepValues.prefix(7))
        let recentExercise = Array(exerciseValues.prefix(7))
        let recentSteady   = Array(steadinessValues.prefix(7))

        let avgSteps    = recentSteps.isEmpty    ? 0 : recentSteps.reduce(0,+)    / Double(recentSteps.count)
        let avgExercise = recentExercise.isEmpty ? 0 : recentExercise.reduce(0,+) / Double(recentExercise.count)
        let avgSteady   = recentSteady.isEmpty   ? 0 : recentSteady.reduce(0,+)   / Double(recentSteady.count)

        // Steps contribution
        let stepRatio = thresholds.adaptiveStepGoal > 0
            ? avgSteps / thresholds.adaptiveStepGoal : 0
        let stepContrib = (stepRatio - 1.0) * 20
        if stepContrib >= 0 {
            deposits.append(BudgetEntry(
                label: "Consistent steps",
                amount: stepContrib,
                isDeposit: true
            ))
        } else {
            withdrawals.append(BudgetEntry(
                label: "Below-goal steps",
                amount: abs(stepContrib),
                isDeposit: false
            ))
        }
        balance += stepContrib

        // Exercise contribution
        let exRatio = thresholds.adaptiveExerciseGoal > 0
            ? avgExercise / thresholds.adaptiveExerciseGoal : 0
        let exContrib = (exRatio - 1.0) * 25
        if exContrib >= 0 {
            deposits.append(BudgetEntry(
                label: "Regular exercise",
                amount: exContrib,
                isDeposit: true
            ))
        } else {
            withdrawals.append(BudgetEntry(
                label: "Missed exercise",
                amount: abs(exContrib),
                isDeposit: false
            ))
        }
        balance += exContrib

        // Steadiness contribution
        if avgSteady > 0 {
            let steadyContrib = (avgSteady - 0.75) * 30
            if steadyContrib >= 0 {
                deposits.append(BudgetEntry(
                    label: "Good gait quality",
                    amount: steadyContrib,
                    isDeposit: true
                ))
            } else {
                withdrawals.append(BudgetEntry(
                    label: "Gait instability",
                    amount: abs(steadyContrib),
                    isDeposit: false
                ))
            }
            balance += steadyContrib
        }

        balance = max(-100, min(100, balance))

        // Trend
        let today7Avg  = avgSteps
        let prev7      = Array(stepValues.dropFirst(7).prefix(7))
        let prev7Avg   = prev7.isEmpty ? avgSteps : prev7.reduce(0,+) / Double(prev7.count)
        let trend: String
        if today7Avg > prev7Avg * 1.05       { trend = "charging" }
        else if today7Avg < prev7Avg * 0.95  { trend = "draining" }
        else                                  { trend = "stable"   }

        let recommendation: String
        switch balance {
        case 30...100:
            recommendation = "Your body budget is healthy. Good time to take on a harder workout."
        case 0..<30:
            recommendation = "Slightly below baseline. Maintain current activity and prioritize sleep."
        case -30..<0:
            recommendation = "Budget is depleted. Focus on recovery — light walks, no intense exercise."
        default:
            recommendation = "Budget is very low. Rest is the priority today."
        }

        return BodyBudget(
            balance: balance,
            trend: trend,
            withdrawals: withdrawals,
            deposits: deposits,
            recommendation: recommendation
        )
    }

    // MARK: - Math Helpers

    func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 1 }
        let mean = values.reduce(0,+) / Double(values.count)
        let variance = values.map { pow($0 - mean, 2) }.reduce(0,+) / Double(values.count)
        return max(sqrt(variance), 0.01)
    }

    func linearSlope(_ values: [Double]) -> Double {
        guard values.count >= 2 else { return 0 }
        let n  = Double(values.count)
        let xs = (0..<values.count).map { Double($0) }
        let xm = xs.reduce(0,+) / n
        let ym = values.reduce(0,+) / n
        let num = zip(xs, values).map { ($0 - xm) * ($1 - ym) }.reduce(0,+)
        let den = xs.map { pow($0 - xm, 2) }.reduce(0,+)
        return den > 0 ? num / den : 0
    }

    func dayOfWeekAverage(values: [Double], targetWeekday: Int) -> Double {
        let calendar = Calendar.current
        var sum = 0.0, count = 0
        for (i, v) in values.enumerated() {
            let date    = calendar.date(byAdding: .day, value: -i, to: Date())!
            let weekday = calendar.component(.weekday, from: date)
            if weekday == targetWeekday { sum += v; count += 1 }
        }
        return count > 0 ? sum / Double(count) : values.reduce(0,+) / Double(values.count)
    }

    func dayOfWeekName(weekday: Int) -> String {
        let names = ["", "Sunday", "Monday", "Tuesday", "Wednesday",
                     "Thursday", "Friday", "Saturday"]
        return weekday < names.count ? names[weekday] : "Tomorrow"
    }
}
