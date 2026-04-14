import Foundation

struct ScreenTimeSummary: Codable {
    let totalMinutes: Int?
    let categories: [ScreenTimeCategory]

    // NEW: date shown on the Screen Time screenshot (ex: "Thursday, December 11")
    // Optional so older saved data can still decode safely.
    let dataDate: Date?
}

struct ScreenTimeCategory: Identifiable, Codable {
    var id: String { name }
    let name: String
    let minutes: Int
}
