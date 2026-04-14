import Foundation
import Vision
import UIKit



/// OCR + parsing for Screen Time screenshots.
/// Reads category/time pairs from plain OCR strings,
/// returns top categories, and extracts the screenshot’s date (month/day),
/// WITHOUT relying on "today/yesterday" text.
final class ScreenTimeAnalyzer {

    static let shared = ScreenTimeAnalyzer()
    private init() {}

    private let queue = DispatchQueue(label: "ScreenTimeAnalyzerOCR")

    enum AnalyzeError: Error {
        case noText
        case noScreenTimeData
        case noCGImage
    }
    
    

    // MARK: - Public API

    func analyze(image: UIImage,
                 completion: @escaping (Result<ScreenTimeSummary, Error>) -> Void) {

        guard let cgImage = image.cgImage else {
            completion(.failure(AnalyzeError.noCGImage))
            return
        }

        let request = VNRecognizeTextRequest { [weak self] request, error in
            if let error = error {
                completion(.failure(error))
                return
            }

            guard self != nil else { return }

            guard let observations = request.results as? [VNRecognizedTextObservation],
                  !observations.isEmpty else {
                completion(.failure(AnalyzeError.noText))
                return
            }

            // Flatten observations into plain strings (no geometry needed).
            let strings: [String] = observations.compactMap { obs in
                guard let best = obs.topCandidates(1).first else { return nil }
                let text = best.string.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : text
            }

            if strings.isEmpty {
                completion(.failure(AnalyzeError.noText))
                return
            }

            print("🟦 OCR TEXT:", strings)

            // Date: ONLY month/day parsing (no "today/yesterday" logic)
            let dataDate = Self.extractScreenTimeDate(from: strings)

            // Categories from adjacent "Label" + "Time" tokens.
            let categories = Self.extractCategories(from: strings, maxCount: 3)

            if categories.isEmpty {
                completion(.failure(AnalyzeError.noScreenTimeData))
            } else {
                let summary = ScreenTimeSummary(
                    totalMinutes: nil,
                    categories: categories,
                    dataDate: dataDate
                )
                completion(.success(summary))
            }
        }

        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        queue.async {
            do {
                try handler.perform([request])
            } catch {
                completion(.failure(error))
            }
        }
    }
}


// MARK: - Internal helpers

private extension ScreenTimeAnalyzer {

    // MARK: Regexes (time)

    /// "5h 6m" or "5 h 6 m"
    static let hmRegex: NSRegularExpression = {
        let pattern = #"(\d+)\s*h\s*(\d+)\s*m"#
        return try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }()

    /// "5h" or "5 h"
    static let hOnlyRegex: NSRegularExpression = {
        let pattern = #"(\d+)\s*h\b"#
        return try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }()

    /// "37m" or "37 m"
    static let mOnlyRegex: NSRegularExpression = {
        let pattern = #"(\d+)\s*m\b"#
        return try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }()

    // MARK: - Date extraction (month/day only)

    /// Extracts a date from OCR tokens like:
    /// - "Monday, December 15"
    /// - "December 15"
    /// - "Dec 15"
    ///
    /// Year is often missing in Screen Time. We:
    /// - Assume current year
    /// - If that lands in the future by > 1 day, subtract 1 year
    ///
    /// Time is set to 12:00 noon to avoid DST edge cases.
    static func extractScreenTimeDate(from strings: [String]) -> Date? {
        let calendar = Calendar.current
        let now = Date()
        let currentYear = calendar.component(.year, from: now)

        // Formatters for the common OCR patterns
        let dfWeekdayFullMonth = DateFormatter()
        dfWeekdayFullMonth.locale = Locale(identifier: "en_US_POSIX")
        dfWeekdayFullMonth.timeZone = .current
        dfWeekdayFullMonth.dateFormat = "EEEE, MMMM d"

        let dfFullMonth = DateFormatter()
        dfFullMonth.locale = Locale(identifier: "en_US_POSIX")
        dfFullMonth.timeZone = .current
        dfFullMonth.dateFormat = "MMMM d"

        let dfWeekdayShortMonth = DateFormatter()
        dfWeekdayShortMonth.locale = Locale(identifier: "en_US_POSIX")
        dfWeekdayShortMonth.timeZone = .current
        dfWeekdayShortMonth.dateFormat = "EEEE, MMM d"

        let dfShortMonth = DateFormatter()
        dfShortMonth.locale = Locale(identifier: "en_US_POSIX")
        dfShortMonth.timeZone = .current
        dfShortMonth.dateFormat = "MMM d"
        
        let dfMonthWithComma = DateFormatter()
        dfMonthWithComma.locale = Locale(identifier: "en_US_POSIX")
        dfMonthWithComma.timeZone = .current
        dfMonthWithComma.dateFormat = "MMMM, d"

        func buildDate(monthDay: Date, year: Int) -> Date? {
            var comps = calendar.dateComponents([.month, .day], from: monthDay)
            comps.year = year
            comps.hour = 12
            comps.minute = 0
            comps.second = 0
            return calendar.date(from: comps)
        }

        // Scoring: prefer real header date lines, avoid "updated" lines, etc.
        struct Candidate {
            let token: String
            let baseParsed: Date
            let score: Int
        }

        var candidates: [Candidate] = []

        for rawToken in strings {
            let t = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            
            var normalized = t
            normalized = normalized.replacingOccurrences(of: "Yesterday, ", with: "", options: .caseInsensitive)
            normalized = normalized.replacingOccurrences(of: "Today, ", with: "", options: .caseInsensitive)
            normalized = normalized.replacingOccurrences(of: "Yesterday ", with: "", options: .caseInsensitive)
            normalized = normalized.replacingOccurrences(of: "Today ", with: "", options: .caseInsensitive)
            normalized = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
            
            if normalized.isEmpty { continue }
            let lower = normalized.lowercased()

            // Reject obvious non-date lines early
            if lower.contains("updated") { continue }
            if lower.contains("avg") { continue }
            if lower.contains("daily average") { continue }

            // Must contain a month word (full or abbreviated) to reduce false positives
            if !containsMonthName(lower) { continue }

            // Try multiple formats
            let parsed =
                dfWeekdayFullMonth.date(from: normalized) ??
                dfWeekdayShortMonth.date(from: normalized) ??
                dfFullMonth.date(from: normalized) ??
                dfShortMonth.date(from: normalized) ??
                dfMonthWithComma.date(from: normalized)

            guard let baseParsed = parsed else { continue }

            var score = 0

            // Prefer weekday + month formats
            if t.contains(",") { score += 2 }
            if startsWithWeekday(lower) { score += 2 }

            // Prefer longer strings like "Monday, December 15" over "December 15"
            score += min(t.count / 10, 2)

            candidates.append(Candidate(token: normalized, baseParsed: baseParsed, score: score))
        }

        guard !candidates.isEmpty else { return nil }

        // Pick best-scoring candidate; tie-breaker = earlier in list (OCR order)
        let best = candidates.enumerated().max { a, b in
            if a.element.score != b.element.score {
                return a.element.score < b.element.score
            }
            return a.offset > b.offset
        }!.element

        // Apply year logic
        guard let guess = buildDate(monthDay: best.baseParsed, year: currentYear) else { return nil }

        let oneDayAhead = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        if guess > oneDayAhead, let lastYearGuess = buildDate(monthDay: best.baseParsed, year: currentYear - 1) {
            print("📅 Parsed Screen Time date (lastYear):", lastYearGuess, "| from token:", best.token)
            return lastYearGuess
        } else {
            print("📅 Parsed Screen Time date:", guess, "| from token:", best.token)
            return guess
        }
    }

    static func startsWithWeekday(_ lower: String) -> Bool {
        return lower.hasPrefix("monday") ||
        lower.hasPrefix("tuesday") ||
        lower.hasPrefix("wednesday") ||
        lower.hasPrefix("thursday") ||
        lower.hasPrefix("friday") ||
        lower.hasPrefix("saturday") ||
        lower.hasPrefix("sunday")
    }

    static func containsMonthName(_ lower: String) -> Bool {
        // Full month names
        if lower.contains("january") || lower.contains("february") || lower.contains("march") ||
            lower.contains("april") || lower.contains("may") || lower.contains("june") ||
            lower.contains("july") || lower.contains("august") || lower.contains("september") ||
            lower.contains("october") || lower.contains("november") || lower.contains("december") {
            return true
        }
        // Common 3-letter abbreviations (OCR often outputs these too)
        if lower.contains("jan") || lower.contains("feb") || lower.contains("mar") ||
            lower.contains("apr") || lower.contains("jun") || lower.contains("jul") ||
            lower.contains("aug") || lower.contains("sep") || lower.contains("sept") ||
            lower.contains("oct") || lower.contains("nov") || lower.contains("dec") {
            return true
        }
        return false
    }

    // MARK: - Category extraction (string-only)

    static func extractCategories(from strings: [String], maxCount: Int) -> [ScreenTimeCategory] {
        var rawPairs: [ScreenTimeCategory] = []

        if strings.count >= 2 {
            for i in 0..<(strings.count - 1) {
                let labelRaw = strings[i]
                let valueRaw = strings[i + 1]

                guard let name = canonicalCategoryName(from: labelRaw) else { continue }
                guard let minutes = minutesInText(valueRaw) else { continue }

                rawPairs.append(ScreenTimeCategory(name: name, minutes: minutes))
            }
        }

        if rawPairs.isEmpty { return [] }

        // Deduplicate by canonical name, keep the largest minutes for each.
        var byName: [String: ScreenTimeCategory] = [:]
        for cat in rawPairs {
            if let existing = byName[cat.name] {
                if cat.minutes > existing.minutes {
                    byName[cat.name] = cat
                }
            } else {
                byName[cat.name] = cat
            }
        }

        var deduped = Array(byName.values)
        deduped.sort { $0.minutes > $1.minutes }
        return Array(deduped.prefix(maxCount))
    }

    static func canonicalCategoryName(from raw: String) -> String? {
        let lower = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        if lower.contains("social") { return "Social" }
        if lower.contains("productiv") || lower.contains("productivit") { return "Productivity & Finance" }
        if lower.contains("other") { return "Other" }
        if lower.contains("shopping") { return "Shopping & Food" }
        if lower.contains("travel") { return "Travel" }
        if lower.contains("information") || lower.contains("reading") { return "Information & Reading" }
        if lower.contains("creativ") { return "Creativity" }

        return nil
    }

    // MARK: - Minute parsing helpers

    private static func minutesFromHM(in string: String) -> Int? {
        let ns = string as NSString
        let range = NSRange(location: 0, length: ns.length)

        guard let match = hmRegex.firstMatch(in: string, options: [], range: range) else {
            return nil
        }

        let hRange = match.range(at: 1)
        let mRange = match.range(at: 2)

        var hours = 0
        var minutes = 0

        if let r = Range(hRange, in: string) { hours = Int(string[r]) ?? 0 }
        if let r = Range(mRange, in: string) { minutes = Int(string[r]) ?? 0 }

        let total = hours * 60 + minutes
        return total > 0 ? total : nil
    }

    private static func minutesFromHOnlyOrMOnly(in string: String) -> Int? {
        let ns = string as NSString
        let range = NSRange(location: 0, length: ns.length)

        if let match = hOnlyRegex.firstMatch(in: string, options: [], range: range) {
            let hRange = match.range(at: 1)
            if let r = Range(hRange, in: string) {
                let hours = Int(string[r]) ?? 0
                return hours > 0 ? hours * 60 : nil
            }
        }

        if let match = mOnlyRegex.firstMatch(in: string, options: [], range: range) {
            let mRange = match.range(at: 1)
            if let r = Range(mRange, in: string) {
                let minutes = Int(string[r]) ?? 0
                return minutes > 0 ? minutes : nil
            }
        }

        return nil
    }

    private static func minutesInText(_ text: String) -> Int? {
        if let total = minutesFromHM(in: text) { return total }
        if let total = minutesFromHOnlyOrMOnly(in: text) { return total }
        return nil
    }
}
