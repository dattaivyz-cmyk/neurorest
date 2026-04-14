import Foundation

enum StepsTier: String, Codable {
    case low
    case normal
    case high

    static func from(steps: Int) -> StepsTier {
        // adjust these thresholds later if you want
        if steps < 5000 { return .low }
        if steps < 9000 { return .normal }
        return .high
    }
}
