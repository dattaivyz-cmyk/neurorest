import Foundation

/// What the user sees after upload.
struct RestInsightResult: Identifiable, Equatable {
    let id = UUID()   // UI identity only

    let dateLabel: String

    let profileTitle: String
    let profileBody: String

    let modifierTitle: String?
    let modifierBody: String?

    let experimentTitle: String
    let experimentSteps: [String]

    let debugSummary: String
}
