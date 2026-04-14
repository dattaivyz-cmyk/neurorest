import Foundation

struct OnboardingAnswer: Codable {
    var questionIndex: Int
    var answer: String
}

// Simple helper to persist answers - tiny wrapper around UserDefaults
class OnboardingStore {
    private let key = "onboarding_answers_v1"
    static let shared = OnboardingStore()

    func save(_ answers: [OnboardingAnswer]) {
        if let data = try? JSONEncoder().encode(answers) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func load() -> [OnboardingAnswer] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let arr = try? JSONDecoder().decode([OnboardingAnswer].self, from: data) else {
            return []
        }
        return arr
    }

    func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
