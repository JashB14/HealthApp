import HealthKit
import Foundation
import Combine

class HealthManager: ObservableObject {
    let healthStore = HKHealthStore()

    // MARK: - Activity
    @Published var stepValues: [Double] = []
    @Published var walkingSpeedValues: [Double] = []
    @Published var walkingAsymmetryValues: [Double] = []
    @Published var walkingSteadinessValues: [Double] = []
    @Published var flightsClimbedValues: [Double] = []
    @Published var exerciseMinuteValues: [Double] = []
    @Published var standMinuteValues: [Double] = []
    @Published var distanceValues: [Double] = []

    // MARK: - Sleep
    @Published var sleepSamples: [SleepDay] = []

    // MARK: - Mindfulness
    @Published var mindfulMinuteValues: [Double] = []

    // MARK: - Audio Exposure
    @Published var audioExposureValues: [Double] = []

    // MARK: - Heart & Vitals
    @Published var restingHRValues: [Double] = []
    @Published var hrvValues: [Double] = []
    @Published var respiratoryValues: [Double] = []

    // MARK: - Body
    @Published var weightValues: [Double] = []

    @Published var isAuthorized = false

    // MARK: - Authorization

    func requestAuthorization() {
        guard HKHealthStore.isHealthDataAvailable() else { return }

        let steps          = HKQuantityType.quantityType(forIdentifier: .stepCount)!
        let walkSpeed      = HKQuantityType.quantityType(forIdentifier: .walkingSpeed)!
        let walkAsymmetry  = HKQuantityType.quantityType(forIdentifier: .walkingAsymmetryPercentage)!
        let walkSteadiness = HKQuantityType.quantityType(forIdentifier: .appleWalkingSteadiness)!
        let flights        = HKQuantityType.quantityType(forIdentifier: .flightsClimbed)!
        let exercise       = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)!
        let stand          = HKQuantityType.quantityType(forIdentifier: .appleStandTime)!
        let distance       = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning)!
        let mindful        = HKObjectType.categoryType(forIdentifier: .mindfulSession)!
        let sleep          = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let audio          = HKQuantityType.quantityType(forIdentifier: .environmentalAudioExposure)!
        let headphones     = HKQuantityType.quantityType(forIdentifier: .headphoneAudioExposure)!
        let restingHR      = HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!
        let hrv            = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
        let respiratory    = HKQuantityType.quantityType(forIdentifier: .respiratoryRate)!
        let weight         = HKQuantityType.quantityType(forIdentifier: .bodyMass)!

        let readTypes: Set<HKObjectType> = [
            steps, walkSpeed, walkAsymmetry, walkSteadiness,
            flights, exercise, stand, distance,
            mindful, sleep,
            audio, headphones,
            restingHR, hrv, respiratory,
            weight
        ]

        healthStore.requestAuthorization(toShare: [], read: readTypes) { success, _ in
            DispatchQueue.main.async {
                self.isAuthorized = success
                if success { self.fetchAll() }
            }
        }
    }

    // MARK: - Fetch All

    func fetchAll() {
        fetchSum(.stepCount,              unit: .count())            { self.stepValues = $0 }
        fetchSum(.flightsClimbed,         unit: .count())            { self.flightsClimbedValues = $0 }
        fetchSum(.appleExerciseTime,      unit: .minute())           { self.exerciseMinuteValues = $0 }
        fetchSum(.appleStandTime,         unit: .minute())           { self.standMinuteValues = $0 }
        fetchSum(.distanceWalkingRunning, unit: .meter())            { self.distanceValues = $0 }
        fetchAvg(.walkingSpeed,           unit: HKUnit(from: "m/s")) { self.walkingSpeedValues = $0 }
        fetchAvg(.walkingAsymmetryPercentage, unit: .percent())      { self.walkingAsymmetryValues = $0 }
        fetchAvg(.appleWalkingSteadiness,     unit: .percent())      { self.walkingSteadinessValues = $0 }
        fetchAvg(.restingHeartRate,    unit: HKUnit(from: "count/min")) { self.restingHRValues = $0 }
        fetchAvg(.heartRateVariabilitySDNN, unit: HKUnit(from: "ms"))  { self.hrvValues = $0 }
        fetchAvg(.respiratoryRate,     unit: HKUnit(from: "count/min")) { self.respiratoryValues = $0 }
        fetchAvg(.environmentalAudioExposure,
                 unit: .decibelAWeightedSoundPressureLevel()) { self.audioExposureValues = $0 }
        fetchAvg(.headphoneAudioExposure,
                 unit: .decibelAWeightedSoundPressureLevel()) { values in
            DispatchQueue.main.async {
                if self.audioExposureValues.isEmpty { self.audioExposureValues = values }
            }
        }
        fetchAvg(.bodyMass, unit: .gramUnit(with: .kilo)) { self.weightValues = $0 }
        fetchSleep()
        fetchMindfulMinutes()
    }

    // MARK: - Sleep

    func fetchSleep() {
        let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let now   = Date()
        let start = Calendar.current.date(byAdding: .day, value: -30, to: now)!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        let query = HKSampleQuery(
            sampleType: type,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: [sort]
        ) { _, samples, _ in
            guard let samples = samples as? [HKCategorySample] else { return }

            var byDay: [String: [HKCategorySample]] = [:]
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"

            for sample in samples {
                let key = f.string(from: sample.startDate)
                byDay[key, default: []].append(sample)
            }

            let sleepDays: [SleepDay] = byDay.compactMap { key, daySamples in
                SleepDay(from: daySamples, dateKey: key)
            }.sorted { $0.date > $1.date }

            DispatchQueue.main.async {
                self.sleepSamples = sleepDays
            }
        }
        healthStore.execute(query)
    }

    // MARK: - Mindful Minutes

    func fetchMindfulMinutes() {
        let type  = HKObjectType.categoryType(forIdentifier: .mindfulSession)!
        let now   = Date()
        let start = Calendar.current.date(byAdding: .day, value: -30, to: now)!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)

        let query = HKSampleQuery(
            sampleType: type,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: nil
        ) { _, samples, _ in
            guard let samples = samples as? [HKCategorySample] else { return }

            var byDay: [String: Double] = [:]
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"

            for sample in samples {
                let key     = f.string(from: sample.startDate)
                let minutes = sample.endDate.timeIntervalSince(sample.startDate) / 60
                byDay[key, default: 0] += minutes
            }

            let sorted = byDay.sorted { $0.key > $1.key }.map { $0.value }
            DispatchQueue.main.async {
                self.mindfulMinuteValues = sorted
            }
        }
        healthStore.execute(query)
    }

    // MARK: - Generic Fetchers

    private func fetchSum(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        completion: @escaping ([Double]) -> Void
    ) {
        fetchStats(
            identifier, unit: unit, option: .cumulativeSum,
            extract: { $0.sumQuantity()?.doubleValue(for: unit) },
            completion: completion
        )
    }

    private func fetchAvg(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        completion: @escaping ([Double]) -> Void
    ) {
        fetchStats(
            identifier, unit: unit, option: .discreteAverage,
            extract: { $0.averageQuantity()?.doubleValue(for: unit) },
            completion: completion
        )
    }

    private func fetchStats(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        option: HKStatisticsOptions,
        extract: @escaping (HKStatistics) -> Double?,
        completion: @escaping ([Double]) -> Void
    ) {
        guard let type = HKQuantityType.quantityType(forIdentifier: identifier) else {
            completion([]); return
        }

        let calendar  = Calendar.current
        let now       = Date()
        let startDate = calendar.date(byAdding: .day, value: -30, to: now)!
        var interval  = DateComponents(); interval.day = 1

        let query = HKStatisticsCollectionQuery(
            quantityType: type,
            quantitySamplePredicate: nil,
            options: option,
            anchorDate: calendar.startOfDay(for: now),
            intervalComponents: interval
        )

        query.initialResultsHandler = { _, results, _ in
            guard let results = results else { completion([]); return }
            var values: [Double] = []
            results.enumerateStatistics(from: startDate, to: now) { stats, _ in
                if let val = extract(stats) { values.append(val) }
            }
            DispatchQueue.main.async { completion(values.reversed()) }
        }

        healthStore.execute(query)
    }
}

// MARK: - Sleep Day Model

struct SleepDay: Identifiable {
    var id = UUID()
    var date: Date
    var dateKey: String
    var totalMinutes: Double
    var deepMinutes: Double
    var remMinutes: Double
    var coreMinutes: Double
    var awakeMinutes: Double
    var efficiency: Double

    init?(from samples: [HKCategorySample], dateKey: String) {
        guard !samples.isEmpty else { return nil }
        self.dateKey = dateKey

        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        self.date = f.date(from: dateKey) ?? Date()

        var deep = 0.0, rem = 0.0, core = 0.0, awake = 0.0

        for s in samples {
            let mins = s.endDate.timeIntervalSince(s.startDate) / 60
            switch s.value {
            case HKCategoryValueSleepAnalysis.asleepDeep.rawValue:  deep  += mins
            case HKCategoryValueSleepAnalysis.asleepREM.rawValue:   rem   += mins
            case HKCategoryValueSleepAnalysis.asleepCore.rawValue:  core  += mins
            case HKCategoryValueSleepAnalysis.awake.rawValue:       awake += mins
            default: break
            }
        }

        self.deepMinutes  = deep
        self.remMinutes   = rem
        self.coreMinutes  = core
        self.awakeMinutes = awake
        self.totalMinutes = deep + rem + core
        self.efficiency   = totalMinutes > 0
            ? totalMinutes / max(totalMinutes + awake, 1) : 0
    }

    var totalHours: Double { totalMinutes / 60 }

    var qualityScore: Double {
        let durationScore = min(totalHours / 8.0, 1.0)
        let effScore      = efficiency
        let deepRemScore  = totalMinutes > 0
            ? min((deepMinutes + remMinutes) / totalMinutes / 0.5, 1.0) : 0
        return (durationScore * 0.4 + effScore * 0.3 + deepRemScore * 0.3) * 100
    }
}
