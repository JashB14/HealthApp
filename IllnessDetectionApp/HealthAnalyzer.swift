import Foundation

// MARK: - Models

struct DailyDataPoint: Identifiable {
    var id = UUID()
    var day: Int
    var value: Double
}

enum RiskLevel {
    case normal, mildStress, elevated, noData
    var label: String {
        switch self {
        case .normal:     return "Good"
        case .mildStress: return "Fair"
        case .elevated:   return "Poor"
        case .noData:     return "No Data"
        }
    }
}

enum TrendDirection {
    case improving, stable, declining
    var symbol: String {
        switch self {
        case .improving: return "↑"
        case .stable:    return "→"
        case .declining: return "↓"
        }
    }
    var label: String {
        switch self {
        case .improving: return "Improving"
        case .stable:    return "Stable"
        case .declining: return "Declining"
        }
    }
}

struct AnalysisResult {
    var riskLevel: RiskLevel
    var anomalyScore: Double
    var recoveryScore: Int
    var readinessLabel: String
    // Activity
    var todaySteps: Double
    var todayDistance: Double
    var todayExercise: Double
    var todayFlights: Double
    var todaySteadiness: Double
    var todayAsymmetry: Double
    var todayWalkSpeed: Double
    // Baselines
    var baselineSteps: Double
    var baselineExercise: Double
    var baselineSteadiness: Double
    // Deltas
    var stepsDelta: Double
    var exerciseDelta: Double
    // Trends
    var stepsTrend: TrendDirection
    var exerciseTrend: TrendDirection
    var steadinessTrend: TrendDirection
    // Confidence & Insights
    var confidenceLevel: Double
    var insights: [String]
    // Sleep & Wellness
    var avgSleepHours: Double
    var sleepQualityScore: Double
    var mindfulMinutesToday: Double
    var avgAudioExposure: Double
    var respiratoryRate: Double
}

// MARK: - Analyzer

class HealthAnalyzer {

    func average(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    func weightedAverage(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let weights = values.indices.map { pow(0.85, Double($0)) }
        let weighted = zip(values, weights).map { $0 * $1 }.reduce(0, +)
        return weighted / weights.reduce(0, +)
    }

    func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 1 }
        let mean = average(values)
        let variance = values.map { pow($0 - mean, 2) }.reduce(0, +) / Double(values.count)
        return max(sqrt(variance), 0.01)
    }

    func zScore(value: Double, mean: Double, std: Double) -> Double {
        guard std > 0 else { return 0 }
        return (value - mean) / std
    }

    func detectTrend(_ values: [Double]) -> TrendDirection {
        guard values.count >= 3 else { return .stable }
        let n     = Double(values.count)
        let xMean = (n - 1) / 2
        let yMean = average(values)
        var num = 0.0, den = 0.0
        for (i, y) in values.enumerated() {
            num += (Double(i) - xMean) * (y - yMean)
            den += pow(Double(i) - xMean, 2)
        }
        let slope = den != 0 ? num / den : 0
        let rel   = yMean != 0 ? slope / yMean : 0
        if rel > 0.01  { return .improving }
        if rel < -0.01 { return .declining }
        return .stable
    }

    func confidenceLevel(values: [[Double]]) -> Double {
        let needed = 7.0
        let scores = values.map { min(Double($0.count), needed) / needed }
        return scores.reduce(0, +) / Double(scores.count)
    }

    // MARK: - Main Analysis

    func analyze(manager: HealthManager) -> AnalysisResult {
        let steps      = manager.stepValues
        let exercise   = manager.exerciseMinuteValues
        let steadiness = manager.walkingSteadinessValues
        let asymmetry  = manager.walkingAsymmetryValues
        let speed      = manager.walkingSpeedValues
        let flights    = manager.flightsClimbedValues
        let distance   = manager.distanceValues

        // Sleep
        let sleepHours    = manager.sleepSamples.prefix(7).map(\.totalHours)
        let avgSleepHours = sleepHours.isEmpty ? 0.0
            : sleepHours.reduce(0,+) / Double(sleepHours.count)
        let sleepQuality  = manager.sleepSamples.first?.qualityScore ?? 0.0

        // Wellness
        let mindful  = manager.mindfulMinuteValues.first ?? 0.0
        let audioArr = manager.audioExposureValues.prefix(7).filter { $0 > 0 }
        let avgAudio = audioArr.isEmpty ? 0.0
            : audioArr.reduce(0,+) / Double(audioArr.count)
        let resp     = manager.respiratoryValues.first ?? 0.0

        let confidence = confidenceLevel(values: [steps, exercise, steadiness])

        guard !steps.isEmpty || !exercise.isEmpty else {
            return emptyResult()
        }

        // Baselines
        let baselineSteps      = weightedAverage(steps)
        let baselineExercise   = weightedAverage(exercise)
        let baselineSteadiness = weightedAverage(steadiness)

        // Today
        let todaySteps      = steps.first      ?? 0
        let todayExercise   = exercise.first   ?? 0
        let todaySteadiness = steadiness.first ?? baselineSteadiness
        let todayAsymmetry  = asymmetry.first  ?? 0
        let todaySpeed      = speed.first      ?? 0
        let todayFlights    = flights.first    ?? 0
        let todayDistance   = distance.first   ?? 0

        // Z-scores
        let stepsZ      = zScore(value: todaySteps,
                                 mean: baselineSteps,
                                 std:  standardDeviation(steps))
        let exerciseZ   = zScore(value: todayExercise,
                                 mean: baselineExercise,
                                 std:  standardDeviation(exercise))
        let steadinessZ = zScore(value: todaySteadiness,
                                 mean: baselineSteadiness,
                                 std:  standardDeviation(steadiness))

        let anomalyScore  = (abs(stepsZ) * 0.35)
                          + (abs(exerciseZ) * 0.35)
                          + (abs(steadinessZ) * 0.30)

        let activityComponent   = max(0, min(1, (stepsZ + 1) / 2))
        let steadinessComponent = todaySteadiness
        let raw           = (activityComponent * 0.5 + steadinessComponent * 0.5) * 100
        let recoveryScore = max(0, min(100, Int(raw)))

        let riskLevel: RiskLevel
        switch anomalyScore {
        case ..<0.8:    riskLevel = .normal
        case 0.8..<1.5: riskLevel = .mildStress
        default:        riskLevel = .elevated
        }

        let readinessLabel: String
        switch recoveryScore {
        case 80...100: readinessLabel = "Very Active"
        case 60...79:  readinessLabel = "Active"
        case 40...59:  readinessLabel = "Moderate"
        case 20...39:  readinessLabel = "Low Activity"
        default:       readinessLabel = "Sedentary"
        }

        let stepsTrend      = detectTrend(steps.reversed())
        let exerciseTrend   = detectTrend(exercise.reversed())
        let steadinessTrend = detectTrend(steadiness.reversed())

        let insights = generateInsights(
            todaySteps:       todaySteps,
            baselineSteps:    baselineSteps,
            todayExercise:    todayExercise,
            baselineExercise: baselineExercise,
            todaySteadiness:  todaySteadiness,
            todayAsymmetry:   todayAsymmetry,
            todaySpeed:       todaySpeed,
            recoveryScore:    recoveryScore,
            stepsTrend:       stepsTrend
        )

        return AnalysisResult(
            riskLevel:           riskLevel,
            anomalyScore:        anomalyScore,
            recoveryScore:       recoveryScore,
            readinessLabel:      readinessLabel,
            todaySteps:          todaySteps,
            todayDistance:       todayDistance,
            todayExercise:       todayExercise,
            todayFlights:        todayFlights,
            todaySteadiness:     todaySteadiness,
            todayAsymmetry:      todayAsymmetry,
            todayWalkSpeed:      todaySpeed,
            baselineSteps:       baselineSteps,
            baselineExercise:    baselineExercise,
            baselineSteadiness:  baselineSteadiness,
            stepsDelta:          todaySteps - baselineSteps,
            exerciseDelta:       todayExercise - baselineExercise,
            stepsTrend:          stepsTrend,
            exerciseTrend:       exerciseTrend,
            steadinessTrend:     steadinessTrend,
            confidenceLevel:     confidence,
            insights:            insights,
            avgSleepHours:       avgSleepHours,
            sleepQualityScore:   sleepQuality,
            mindfulMinutesToday: mindful,
            avgAudioExposure:    avgAudio,
            respiratoryRate:     resp
        )
    }

    // MARK: - Insights

    private func generateInsights(
        todaySteps: Double,      baselineSteps: Double,
        todayExercise: Double,   baselineExercise: Double,
        todaySteadiness: Double, todayAsymmetry: Double,
        todaySpeed: Double,      recoveryScore: Int,
        stepsTrend: TrendDirection
    ) -> [String] {
        var msgs: [String] = []

        let stepRatio = baselineSteps > 0 ? todaySteps / baselineSteps : 1
        if stepRatio < 0.5 {
            msgs.append("Steps today are significantly below your baseline — less than half your usual activity.")
        } else if stepRatio < 0.75 {
            msgs.append("You're about \(Int((1 - stepRatio) * 100))% below your usual step count today.")
        } else if stepRatio > 1.25 {
            msgs.append("Great day — steps are \(Int((stepRatio - 1) * 100))% above your baseline.")
        }

        if todaySteadiness > 0 {
            if todaySteadiness < 0.6 {
                msgs.append("Walking steadiness is low — may indicate fatigue or worth monitoring.")
            } else if todaySteadiness > 0.85 {
                msgs.append("Walking steadiness is excellent — a good indicator of physical readiness.")
            }
        }

        if todayAsymmetry > 0.15 {
            msgs.append("Walking asymmetry is elevated at \(Int(todayAsymmetry * 100))%. This can reflect fatigue or muscle imbalance.")
        }

        if todaySpeed > 0 {
            msgs.append("Average walking speed today: \(String(format: "%.1f", todaySpeed * 3.6)) km/h.")
        }

        if todayExercise < 10 && baselineExercise > 20 {
            msgs.append("Exercise minutes are well below your usual level today.")
        }

        if recoveryScore >= 75 {
            msgs.append("Activity levels look strong. Good day for a workout.")
        } else if recoveryScore < 40 {
            msgs.append("Low activity detected. Consider a walk or light movement.")
        }

        if msgs.isEmpty {
            msgs.append("Activity levels are within your normal range today.")
        }
        return msgs
    }

    // MARK: - Empty Result

    private func emptyResult() -> AnalysisResult {
        AnalysisResult(
            riskLevel:           .noData,
            anomalyScore:        0,
            recoveryScore:       0,
            readinessLabel:      "Awaiting Data",
            todaySteps:          0,
            todayDistance:       0,
            todayExercise:       0,
            todayFlights:        0,
            todaySteadiness:     0,
            todayAsymmetry:      0,
            todayWalkSpeed:      0,
            baselineSteps:       0,
            baselineExercise:    0,
            baselineSteadiness:  0,
            stepsDelta:          0,
            exerciseDelta:       0,
            stepsTrend:          .stable,
            exerciseTrend:       .stable,
            steadinessTrend:     .stable,
            confidenceLevel:     0,
            insights:            ["Walk around a bit — data will appear here shortly."],
            avgSleepHours:       0,
            sleepQualityScore:   0,
            mindfulMinutesToday: 0,
            avgAudioExposure:    0,
            respiratoryRate:     0
        )
    }
}
