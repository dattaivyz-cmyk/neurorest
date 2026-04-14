import Foundation

/// Usage split into 4 time blocks of a day, in minutes.
struct DayPartUsage: Codable, Equatable {
    let night: Int      // 0–6
    let morning: Int    // 6–12
    let afternoon: Int  // 12–18
    let evening: Int    // 18–24

    var total: Int {
        night + morning + afternoon + evening
    }

    static let empty = DayPartUsage(night: 0, morning: 0, afternoon: 0, evening: 0)
}
