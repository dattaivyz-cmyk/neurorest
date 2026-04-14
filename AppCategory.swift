import Foundation

enum AppCategory: String, CaseIterable, Codable {
    case social
    case entertainment
    case productivity
    case education
    case creativity
    case utilities
    case other

    var displayName: String {
        switch self {
        case .social: return "Social"
        case .entertainment: return "Entertainment"
        case .productivity: return "Productivity"
        case .education: return "Education"
        case .creativity: return "Creativity"
        case .utilities: return "Utilities"
        case .other: return "Other"
        }
    }
}
