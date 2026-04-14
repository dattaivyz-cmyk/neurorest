//
//  HealthManager.swift
//  NeuroRest
//

import Foundation
import HealthKit
import Combine

@MainActor
class HealthManager: ObservableObject {

    @Published var isAuthorized: Bool = false

    private let healthStore = HKHealthStore()

    private let typesToRead: Set<HKObjectType> = [
        HKObjectType.quantityType(forIdentifier: .stepCount)!,
        HKObjectType.quantityType(forIdentifier: .heartRate)!,
        HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
    ]


    // MARK: - CHECK AUTHORIZATION
    func checkAuthorization() {
        print("\n🔍🔍🔍 DEBUG — checkAuthorization() CALLED")
        print("Thread is main? \(Thread.isMainThread)\n")

        var allAuthorized = true

        for type in typesToRead {
            let status = healthStore.authorizationStatus(for: type)

            let statusLabel: String = {
                switch status {
                case .notDetermined: return "0 = NOT DETERMINED"
                case .sharingDenied: return "1 = READ ALLOWED (or Denied if write)"
                case .sharingAuthorized: return "2 = WRITE ENABLED"
                @unknown default: return "\(status.rawValue) = UNKNOWN"
                }
            }()

            print("   • \(type.identifier) => \(statusLabel) (raw: \(status.rawValue))")

            // IMPORTANT:
            // For READ permissions, both 1 and 2 mean "usable".
            if status == .notDetermined {
                allAuthorized = false
            }
        }

        print("\n🔄 FINAL RESULT — calculated isAuthorized = \(allAuthorized)\n")

        self.isAuthorized = allAuthorized
    }


    // MARK: - REQUEST AUTHORIZATION
    func requestAuthorization() async {

        print("\n📡📡📡 DEBUG — requestAuthorization() CALLED")
        await MainActor.run {
            print("Thread is main? \(Thread.isMainThread)")
        }
        print("")

        print("👉 Requesting permission for:")
        for t in typesToRead { print("   - \(t.identifier)") }

        print("\n⚠️ EXPECT POPUP NOW… If you don't see it → entitlement wrong.\n")

        do {
            try await healthStore.requestAuthorization(
                toShare: [],
                read: typesToRead
            )

            print("\n✅ AUTH POPUP COMPLETED (user tapped allow/deny)\n")
        }
        catch {
            print("❌ ERROR requesting authorization:", error.localizedDescription)
        }

        print("🔁 Re-checking after authorization…")
        checkAuthorization()
        print("🏁 FINAL isAuthorized = \(isAuthorized)\n")
    }


    // MARK: - FETCH STEPS
    func fetchSteps(completion: @escaping (Double) -> Void) {
        print("📤 DEBUG — fetchSteps() CALLED")

        guard let type = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            print("❌ Missing stepCount type!")
            completion(0)
            return
        }

        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())

        let query = HKStatisticsQuery(
            quantityType: type,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum
        ) { _, stats, error in

            if let error = error {
                print("❌ fetchSteps ERROR: \(error.localizedDescription)")
            }

            let value = stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0
            print("📊 Steps Today = \(value)")

            DispatchQueue.main.async { completion(value) }
        }

        healthStore.execute(query)
    }


    // MARK: - FETCH HEART RATE
    func fetchLatestHeartRate(completion: @escaping (Double?) -> Void) {
        print("📤 DEBUG — fetchLatestHeartRate() CALLED")

        guard let type = HKObjectType.quantityType(forIdentifier: .heartRate) else {
            print("❌ Missing heartRate type!")
            completion(nil)
            return
        }

        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]

        let query = HKSampleQuery(
            sampleType: type,
            predicate: nil,
            limit: 1,
            sortDescriptors: sort
        ) { _, samples, error in

            if let error = error {
                print("❌ fetchHR ERROR: \(error.localizedDescription)")
            }

            let bpm = (samples?.first as? HKQuantitySample)?
                .quantity.doubleValue(for: HKUnit(from: "count/min"))

            print("❤️ Latest HR = \(bpm ?? -1)")
            DispatchQueue.main.async { completion(bpm) }
        }

        healthStore.execute(query)
    }


    // MARK: - FETCH SLEEP
    func fetchSleepForLastNight(completion: @escaping (Double) -> Void) {
        print("📤 DEBUG — fetchSleepForLastNight() CALLED")

        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            print("❌ Missing sleepAnalysis type!")
            completion(0)
            return
        }

        // Last night = yesterday at 12 PM → today at 12 PM
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: -1, to: today)!
        let end = today

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]

        let query = HKSampleQuery(
            sampleType: type,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: sort
        ) { _, rawSamples, error in

            if let error = error {
                print("❌ Sleep Query ERROR:", error.localizedDescription)
            }

            let samples = rawSamples as? [HKCategorySample] ?? []

            let asleepValues: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue,
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
            ]

            let inBedValue = HKCategoryValueSleepAnalysis.inBed.rawValue

            // Separate by type:
            let asleepSamples = samples.filter { asleepValues.contains($0.value) }
            let inBedSamples = samples.filter { $0.value == inBedValue }

            // The rule:
            let targetSamples = asleepSamples.isEmpty ? inBedSamples : asleepSamples

            // Total seconds
            let totalSeconds = targetSamples
                .map { $0.endDate.timeIntervalSince($0.startDate) }
                .reduce(0, +)

            let hours = totalSeconds / 3600

            print("😴 FINAL SLEEP (hr): \(hours)")
            print("   asleep samples: \(asleepSamples.count)")
            print("   inBed samples:  \(inBedSamples.count)")

            DispatchQueue.main.async {
                completion(hours)
            }
        }

        healthStore.execute(query)
    }
    
    // MARK: - FETCH STEPS (for a specific date)
    func fetchSteps(for date: Date, completion: @escaping (Double) -> Void) {
        print("📤 DEBUG - fetchSteps(for:) CALLED for date:", date)

        guard let type = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            print("❌ Missing stepCount type!")
            completion(0)
            return
        }

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
            completion(0)
            return
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)

        let query = HKStatisticsQuery(
            quantityType: type,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum
        ) { _, stats, error in

            if let error = error {
                print("❌ fetchSteps(for:) ERROR:", error.localizedDescription)
            }

            let value = stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0
            print("📊 Steps for day =", value)

            DispatchQueue.main.async { completion(value) }
        }

        healthStore.execute(query)
    }

    // MARK: - FETCH SLEEP (aligned to a specific "day")
    // We interpret this as "sleep that happened the night before that date".
    // Example: for Dec 15, window is Dec 14 12:00 -> Dec 15 12:00 (same logic as your existing method).
    func fetchSleep(for date: Date, completion: @escaping (Double) -> Void) {
        print("📤 DEBUG - fetchSleep(for:) CALLED for date:", date)

        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            print("❌ Missing sleepAnalysis type!")
            completion(0)
            return
        }

        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: date)
        guard let start = calendar.date(byAdding: .day, value: -1, to: dayStart) else {
            completion(0)
            return
        }
        let end = dayStart

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]

        let query = HKSampleQuery(
            sampleType: type,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: sort
        ) { _, rawSamples, error in

            if let error = error {
                print("❌ fetchSleep(for:) ERROR:", error.localizedDescription)
            }

            let samples = rawSamples as? [HKCategorySample] ?? []

            let asleepValues: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue,
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
            ]

            let inBedValue = HKCategoryValueSleepAnalysis.inBed.rawValue

            let asleepSamples = samples.filter { asleepValues.contains($0.value) }
            let inBedSamples = samples.filter { $0.value == inBedValue }

            let targetSamples = asleepSamples.isEmpty ? inBedSamples : asleepSamples

            let totalSeconds = targetSamples
                .map { $0.endDate.timeIntervalSince($0.startDate) }
                .reduce(0, +)

            let hours = totalSeconds / 3600

            print("😴 Sleep hours for aligned night =", hours)
            print("   asleep samples:", asleepSamples.count, "inBed samples:", inBedSamples.count)

            DispatchQueue.main.async { completion(hours) }
        }

        healthStore.execute(query)
    }
    
    func debugDumpAllSleepSamples() {
        print("\n🔎 DEBUG — Dumping ALL sleep samples (no date filter)\n")

        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            print("❌ Missing sleepAnalysis type")
            return
        }

        let predicate = HKQuery.predicateForSamples(withStart: .distantPast, end: Date())
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]

        let q = HKSampleQuery(sampleType: type,
                              predicate: predicate,
                              limit: 50,
                              sortDescriptors: sort) { _, samples, error in

            if let error = error {
                print("❌ Sleep Dump ERROR:", error.localizedDescription)
                return
            }

            let list = samples as? [HKCategorySample] ?? []

            if list.isEmpty {
                print("⚠️ No sleep samples found at all")
            }

            for s in list {
                print("""
                -----------------------------------
                value: \(s.value)
                start: \(s.startDate)
                end:   \(s.endDate)
                hours: \((s.endDate.timeIntervalSince(s.startDate)/3600).rounded(toPlaces: 2))
                """)
            }
            print("-----------------------------------\n")
        }

        healthStore.execute(q)
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
}
