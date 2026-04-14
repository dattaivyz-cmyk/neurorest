import Foundation

/// Small, Codable snapshot of the insight for persistence.
/// (No UUID, no custom decode issues)
struct RestInsightStored: Codable, Equatable {
    let dateLabel: String
    let profileTitle: String
    let profileBody: String
    let modifierTitle: String?
    let modifierBody: String?
    let experimentTitle: String
    let experimentSteps: [String]
}

struct ScreenTimeStoredData: Codable {
    let summary: ScreenTimeSummary
    let socialUsage: DayPartUsage?
    let insight: RestInsightStored?   // <-- store this, not RestInsightResult
    let timestamp: Date
}

final class ScreenTimeStore {

    static let shared = ScreenTimeStore()
    private init() {}

    private let key = "latest_screentime_summary"

    func save(summary: ScreenTimeSummary,
              socialUsage: DayPartUsage? = nil,
              insight: RestInsightStored? = nil) {

        let stored = ScreenTimeStoredData(
            summary: summary,
            socialUsage: socialUsage,
            insight: insight,
            timestamp: Date()
        )

        do {
            let data = try JSONEncoder().encode(stored)
            UserDefaults.standard.set(data, forKey: key)
        } catch {
            print("🔴 Failed to encode ScreenTimeStoredData:", error)
        }
    }

    func load() -> ScreenTimeStoredData? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }

        do {
            return try JSONDecoder().decode(ScreenTimeStoredData.self, from: data)
        } catch {
            print("🔴 Failed to decode ScreenTimeStoredData:", error)
            return nil
        }
    }
    
    func updateInsight(_ insight: RestInsightStored?) {
        guard let existing = load() else { return }

        let updated = ScreenTimeStoredData(
            summary: existing.summary,
            socialUsage: existing.socialUsage,
            insight: insight,
            timestamp: existing.timestamp
        )

        do {
            let data = try JSONEncoder().encode(updated)
            UserDefaults.standard.set(data, forKey: key)
        } catch {
            print("🔴 Failed to encode updated ScreenTimeStoredData:", error)
        }
    }

    func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
