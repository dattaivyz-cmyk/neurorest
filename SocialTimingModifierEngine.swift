import Foundation

enum SocialTimingModifierEngine {

    enum ModKind: String, Codable {
        case morningSpike
        case nightSpike
        case spreadAllDay
        case afternoonDip
        case none
    }

    struct Modifier {
        let kind: ModKind
        let title: String
        let body: String
    }

    static func modifier(for parts: DayPartUsage) -> Modifier? {
        let total = parts.total
        guard total > 0 else { return nil }

        // Fractions (0.0 - 1.0)
        let nightF = Double(parts.night) / Double(total)
        let morningF = Double(parts.morning) / Double(total)
        let afternoonF = Double(parts.afternoon) / Double(total)
        let eveningF = Double(parts.evening) / Double(total)

        // Night / late-heavy
        if (eveningF + nightF) >= 0.55, (eveningF >= 0.30 || nightF >= 0.25) {
            return Modifier(
                kind: .nightSpike,
                title: "Social landed late (higher sleep-friction risk)",
                body: """
                A late-heavy pattern tends to keep arousal systems active close to sleep.
                Even if total minutes aren’t huge, late novelty can increase sleep-onset friction and next-day irritability.
                """
            )
        }

        // Morning spike
        if morningF >= 0.40, (morningF >= max(afternoonF, eveningF, nightF)) {
            return Modifier(
                kind: .morningSpike,
                title: "Morning spike (attention set-point shifts early)",
                body: """
                When social novelty hits early, the brain can stay in “scan mode” longer.
                That often makes deep focus feel harder later because the baseline expectation becomes high-stimulus.
                """
            )
        }

        // Spread all day (3+ meaningful parts)
        let mins = [parts.night, parts.morning, parts.afternoon, parts.evening]
        let meaningfulParts = mins.filter { $0 >= max(5, total / 6) }.count
        if meaningfulParts >= 3 {
            return Modifier(
                kind: .spreadAllDay,
                title: "Scattered micro-doses (context-switch cost)",
                body: """
                Social was spread across multiple day parts.
                Frequent checking creates repeated context switches - the brain pays a re-entry cost each time, which can feel like mental “drag.”
                """
            )
        }

        // Optional: Afternoon dip pattern
        if afternoonF <= 0.10, (morningF + eveningF) >= 0.70 {
            return Modifier(
                kind: .afternoonDip,
                title: "Two-peak pattern (morning + evening)",
                body: """
                Social clustered into two peaks instead of being evenly spaced.
                This often maps to “energize in the morning, unwind at night” - but the night peak can become a wind-down substitute.
                """
            )
        }

        return nil
    }
}
