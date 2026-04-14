import Foundation
import Vision
import UIKit

/// Analyzes the Social-only Screen Time graph (the page that shows
/// the blue bars for Social) and estimates how the *total Social minutes*
/// are distributed across 4 day parts:
///
///  - Night:      0–6
///  - Morning:    6–12
///  - Afternoon:  12–18
///  - Evening:    18–24
///
/// We do *not* try to derive absolute minutes from the bar heights.
/// Instead we use the known Social total (from the main screenshot)
/// and distribute that total according to how much blue area appears
/// in each time-of-day region of the graph.
final class SocialGraphAnalyzer {

    static let shared = SocialGraphAnalyzer()
    private init() {}

    private let queue = DispatchQueue(label: "SocialGraphAnalyzer")

    enum AnalyzeError: Error {
        case noCGImage
        case noText
        case couldNotLocateGraph
        case noBarPixels
        case invalidTotalMinutes
    }

    // Turn this off once we’re happy
    private let debugLogging = true

    // MARK: - Public API

    /// `totalMinutes` is the *known* Social total (e.g. 50m) from the main Screen Time screenshot.
    func analyze(
        image: UIImage,
        totalMinutes: Int,
        completion: @escaping (Result<DayPartUsage, Error>) -> Void
    ) {
        guard totalMinutes > 0 else {
            completion(.failure(AnalyzeError.invalidTotalMinutes))
            return
        }

        guard let cgImage = image.cgImage else {
            completion(.failure(AnalyzeError.noCGImage))
            return
        }

        if debugLogging {
            print("📊 SocialGraphAnalyzer: starting analysis")
            print("   • totalMinutes =", totalMinutes)
            print("   • image size   =", cgImage.width, "x", cgImage.height)
        }

        let request = VNRecognizeTextRequest { [weak self] request, error in
            if let error = error {
                completion(.failure(error))
                return
            }

            guard let self = self else { return }

            guard let observations = request.results as? [VNRecognizedTextObservation],
                  !observations.isEmpty else {
                completion(.failure(AnalyzeError.noText))
                return
            }

            let items: [RecognizedItem] = observations.compactMap { obs in
                guard let best = obs.topCandidates(1).first else { return nil }
                let text = best.string.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return nil }
                return RecognizedItem(text: text, box: obs.boundingBox)
            }

            if self.debugLogging {
                print("📊 OCR items count:", items.count)
                for item in items {
                    print(String(format: "   • \"%@\" @ x=%.3f y=%.3f w=%.3f h=%.3f",
                                 item.text, item.box.origin.x, item.box.origin.y,
                                 item.box.size.width, item.box.size.height))
                }
            }

            // Estimate the rectangle of the Social bar graph.
            guard let graphRect = Self.estimateGraphRect(from: items) else {
                if self.debugLogging {
                    print("❌ Could not locate graph rect from text positions.")
                }
                completion(.failure(AnalyzeError.couldNotLocateGraph))
                return
            }

            if self.debugLogging {
                print("📐 Graph rect (normalized Vision coords):",
                      String(format: "x=%.3f y=%.3f w=%.3f h=%.3f",
                             graphRect.origin.x, graphRect.origin.y,
                             graphRect.size.width, graphRect.size.height))
            }

            // Extract time anchors: where "12 AM", "6 AM", "12 PM", "6 PM" actually sit.
            let anchors = Self.extractTimeAnchors(from: items)
            if self.debugLogging {
                print("⏱ Time anchors (normalized):")
                for a in anchors {
                    print(String(format: "   • hour %.1f at x=%.3f", a.hour, a.x))
                }
            }

            self.queue.async {
                let result = Self.measureDayParts(
                    cgImage: cgImage,
                    graphRectNorm: graphRect,
                    timeAnchorsNorm: anchors,
                    totalMinutes: totalMinutes,
                    debugLogging: self.debugLogging
                )
                completion(result)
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

private struct RecognizedItem {
    let text: String
    /// Vision normalized box (0,0 = bottom-left)
    let box: CGRect
}

private struct TimeAnchorNorm {
    /// Hour of day this label represents (0–24).
    let hour: Double
    /// Normalized X (0–1, Vision coordinate space).
    let x: CGFloat
}

private struct TimeAnchorPixel {
    let hour: Double
    let x: Int
}

private extension SocialGraphAnalyzer {

    // MARK: Graph rect estimation

    /// Find the approximate rectangle that contains just the Social bar chart.
    static func estimateGraphRect(from items: [RecognizedItem]) -> CGRect? {
        // "Screen Time" label above the graph.
        let screenTimeCandidates = items.filter { $0.text.lowercased().contains("screen time") }
        guard let screenTime = screenTimeCandidates.min(by: { $0.box.minY < $1.box.minY }) else {
            return nil
        }

        // "Daily Average" label below the graph.
        let dailyAverageCandidates = items.filter { $0.text.lowercased().contains("daily average") }
        guard let dailyAverage = dailyAverageCandidates.min(by: { $0.box.minY < $1.box.minY }) else {
            return nil
        }

        // X-axis time labels: "12 AM", "6 AM", "12 PM", "6 PM".
        let timeLabels = items.filter { isTimeLabel($0.text) }

        // Horizontal range – fall back to Screen Time width if time labels are missing.
        let defaultLeft: CGFloat = max(screenTime.box.minX - 0.05, 0.05)
        let defaultRight: CGFloat = min(screenTime.box.maxX + 0.05, 0.95)

        let minX = timeLabels.map { $0.box.minX }.min() ?? defaultLeft
        let maxX = timeLabels.map { $0.box.maxX }.max() ?? defaultRight

        let leftX = max(minX - 0.03, 0.05)
        let rightX = min(maxX + 0.03, 0.95)

        // Vertical range – between Screen Time and Daily Average.
        let topY = screenTime.box.minY - 0.03
        let bottomY = dailyAverage.box.maxY + 0.02

        let height = max(topY - bottomY, 0.05)
        let width = max(rightX - leftX, 0.1)

        return CGRect(x: leftX, y: bottomY, width: width, height: height)
    }

    // MARK: Time anchors

    static func extractTimeAnchors(from items: [RecognizedItem]) -> [TimeAnchorNorm] {
        var anchors: [TimeAnchorNorm] = []

        for item in items {
            if let hour = hourFromTimeLabel(item.text) {
                anchors.append(TimeAnchorNorm(hour: hour, x: item.box.midX))
            }
        }

        // Sort left → right.
        anchors.sort { $0.x < $1.x }
        return anchors
    }

    /// Parse "12 AM", "6 AM", "12 PM", "6 PM", or "6AM"/"6PM" into an hour 0–24.
    private static func hourFromTimeLabel(_ raw: String) -> Double? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        if cleaned.isEmpty { return nil }
        guard cleaned.hasSuffix("AM") || cleaned.hasSuffix("PM") else { return nil }

        let suffix = cleaned.hasSuffix("AM") ? "AM" : "PM"
        let numberPart = String(cleaned.dropLast(2))

        guard let number = Int(numberPart),
              (1...12).contains(number) else {
            return nil
        }

        switch suffix {
        case "AM":
            // 12AM = 0h
            return number == 12 ? 0.0 : Double(number)
        case "PM":
            // 12PM = 12h
            return number == 12 ? 12.0 : Double(number + 12)
        default:
            return nil
        }
    }

    private static func isTimeLabel(_ raw: String) -> Bool {
        return hourFromTimeLabel(raw) != nil
    }

    // MARK: - Pixel-based day-part measurement

    static func measureDayParts(
        cgImage: CGImage,
        graphRectNorm: CGRect,
        timeAnchorsNorm: [TimeAnchorNorm],
        totalMinutes: Int,
        debugLogging: Bool
    ) -> Result<DayPartUsage, Error> {

        let width = cgImage.width
        let height = cgImage.height

        // Convert normalized rect (Vision origin bottom-left)
        // to pixel rect (CoreGraphics origin top-left).
        let norm = graphRectNorm

        let graphX = max(Int(norm.minX * CGFloat(width)), 0)
        let graphWidth = max(Int(norm.width * CGFloat(width)), 1)

        let graphTopY = max(Int((1.0 - norm.maxY) * CGFloat(height)), 0)
        let graphHeight = max(Int(norm.height * CGFloat(height)), 1)
        let graphBottomY = min(graphTopY + graphHeight, height)

        if debugLogging {
            print("📐 Pixel graph rect:")
            print("   • x =", graphX, "width =", graphWidth)
            print("   • topY =", graphTopY, "bottomY =", graphBottomY, "height =", graphHeight)
        }

        guard let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let ptr = CFDataGetBytePtr(data) else {
            return .failure(AnalyzeError.noBarPixels)
        }

        let bytesPerRow = cgImage.bytesPerRow
        let bytesPerPixel = 4

        // Convert time anchors to pixel X positions.
        let anchorsPixel: [TimeAnchorPixel] = timeAnchorsNorm.map { anchor in
            let xPix = Int(anchor.x * CGFloat(width))
            return TimeAnchorPixel(hour: anchor.hour, x: xPix)
        }.sorted { $0.x < $1.x }

        if debugLogging {
            print("⏱ Anchors in pixels:")
            for a in anchorsPixel {
                print("   • hour", a.hour, "at pixel x =", a.x)
            }
        }

        // Build an hour-mapping closure (12AM anchored if we have it).
        let hourForPixelX: (Int) -> Double = {
            if let zeroAnchor = anchorsPixel.first(where: { abs($0.hour) < 0.1 }) {
                var perHourSamples: [Double] = []
                for a in anchorsPixel where a.hour > 0.5 {
                    let dx = Double(a.x - zeroAnchor.x)
                    let dh = a.hour
                    if dh > 0.1 {
                        perHourSamples.append(dx / dh)
                    }
                }

                if !perHourSamples.isEmpty {
                    let pxPerHour = perHourSamples.reduce(0, +) / Double(perHourSamples.count)

                    if debugLogging {
                        print("⏱ Hour mapping (12AM anchored):")
                        print("   • origin (12AM) pixel x =", zeroAnchor.x)
                        print("   • pxPerHour ≈", pxPerHour)
                    }

                    return { x in
                        let raw = Double(x - zeroAnchor.x) / pxPerHour
                        return max(0.0, min(23.99, raw))
                    }
                }
            }

            // Fallback: piecewise between anchors, then full 0–24.
            if anchorsPixel.count >= 2 {
                return { x in
                    let first = anchorsPixel.first!
                    let last = anchorsPixel.last!

                    if x <= first.x {
                        let a0 = first
                        let a1 = anchorsPixel[1]
                        let t = Double(x - a0.x) / Double(max(a1.x - a0.x, 1))
                        let h = a0.hour + t * (a1.hour - a0.hour)
                        return max(0.0, min(23.99, h))
                    }

                    if x >= last.x {
                        let a0 = anchorsPixel[anchorsPixel.count - 2]
                        let a1 = last
                        let t = Double(x - a0.x) / Double(max(a1.x - a0.x, 1))
                        let h = a0.hour + t * (a1.hour - a0.hour)
                        return max(0.0, min(23.99, h))
                    }

                    for i in 0..<(anchorsPixel.count - 1) {
                        let a0 = anchorsPixel[i]
                        let a1 = anchorsPixel[i + 1]
                        if x >= a0.x && x <= a1.x {
                            let t = Double(x - a0.x) / Double(max(a1.x - a0.x, 1))
                            let h = a0.hour + t * (a1.hour - a0.hour)
                            return max(0.0, min(23.99, h))
                        }
                    }

                    let t = Double(x - graphX) / Double(max(graphWidth - 1, 1))
                    let h = t * 24.0
                    return max(0.0, min(23.99, h))
                }
            } else {
                return { x in
                    let t = Double(x - graphX) / Double(max(graphWidth - 1, 1))
                    let h = t * 24.0
                    return max(0.0, min(23.99, h))
                }
            }
        }()

        if debugLogging {
            let step = max(graphWidth / 4, 1)
            let sampleXs = stride(from: graphX, to: graphX + graphWidth, by: step).map { $0 }
            print("⏱ Sample X→hour mappings:")
            for x in sampleXs {
                let h = hourForPixelX(x)
                print("   • x =", x, "→ hour", String(format: "%.2f", h))
            }
        }

        // --- Baseline (0-line) detection – scan a band near the bottom ---

        let searchBand = 60   // pixels from bottom of graph to scan
        let searchTopRow = max(graphBottomY - searchBand, graphTopY)
        var bestRowY = graphBottomY - 1
        var bestRowCount = -1

        if debugLogging {
            print("🧱 Baseline detection: scanning rows",
                  searchTopRow, "to", graphBottomY - 1)
        }

        for y in searchTopRow..<graphBottomY {
            var rowBlue = 0
            for x in graphX..<(graphX + graphWidth) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let a = ptr[offset]
                let r = ptr[offset + 1]
                let g = ptr[offset + 2]
                let b = ptr[offset + 3]
                if isBarBluePixel(a: a, r: r, g: g, b: b) {
                    rowBlue += 1
                }
            }

            if debugLogging {
                print("   • row y=\(y) -> blueCount=\(rowBlue)")
            }

            if rowBlue > bestRowCount {
                bestRowCount = rowBlue
                bestRowY = y
            }
        }

        let baselineY = bestRowY
        if debugLogging {
            print("🧱 Baseline chosen at y=\(baselineY) with blueCount=\(bestRowCount)")
        }

        // --- Per-column samples: measure continuous bar height above baseline ---

        struct ColumnSample {
            let hour: Double
            let bucket: Int
            let height: Int  // bar height in pixels for this column
        }

        var samples: [ColumnSample] = []

        var bucketColumnCount = [Int](repeating: 0, count: 4)
        var bucketMinHour = [Double](repeating: 999, count: 4)
        var bucketMaxHour = [Double](repeating: -999, count: 4)

        for x in graphX..<(graphX + graphWidth) {
            let hour = hourForPixelX(x)

            let bucketIndex: Int
            switch hour {
            case 0 ..< 6:   bucketIndex = 0   // Night
            case 6 ..< 12:  bucketIndex = 1   // Morning
            case 12 ..< 18: bucketIndex = 2   // Afternoon
            default:        bucketIndex = 3   // Evening
            }

            bucketColumnCount[bucketIndex] += 1
            bucketMinHour[bucketIndex] = min(bucketMinHour[bucketIndex], hour)
            bucketMaxHour[bucketIndex] = max(bucketMaxHour[bucketIndex], hour)

            var heightPixels = 0
            var inRun = false

            // Scan upwards from just above baseline toward the top of the graph.
            let startY = max(graphTopY, baselineY - 1)
            if startY >= graphTopY {
                for y in stride(from: startY, through: graphTopY, by: -1) {
                    let offset = y * bytesPerRow + x * bytesPerPixel
                    let a = ptr[offset]
                    let r = ptr[offset + 1]
                    let g = ptr[offset + 2]
                    let b = ptr[offset + 3]

                    if isBarBluePixel(a: a, r: r, g: g, b: b) {
                        inRun = true
                        heightPixels += 1
                    } else if inRun {
                        // Continuous blue run ended – stop.
                        break
                    }
                }
            }

            if heightPixels > 0 {
                samples.append(ColumnSample(hour: hour, bucket: bucketIndex, height: heightPixels))
            }
        }

        if samples.isEmpty {
            if debugLogging {
                print("❌ No blue bar pixels detected after baseline+run logic.")
            }
            return .failure(AnalyzeError.noBarPixels)
        }

        // --- Noise calibration on heights and *non-linear* weighting ---

        let heightValues = samples.map { $0.height }.sorted()
        guard let maxHeight = heightValues.last else {
            if debugLogging { print("❌ No heights to calibrate.") }
            return .failure(AnalyzeError.noBarPixels)
        }

        // Use lower 60% as "noise-ish" band.
        let trimFraction = 0.6
        let trimCount = max(1, Int(Double(heightValues.count) * trimFraction))
        let noiseSlice = heightValues[0..<trimCount]
        let noiseSum = noiseSlice.reduce(0, +)
        let noiseLevelRaw = noiseSum / noiseSlice.count
        let noiseLevel = max(2, noiseLevelRaw)    // at least 2px baseline
        let hardZeroThreshold = noiseLevel        // adjusted <= this → 0

        var bucketWeights = [Int](repeating: 0, count: 4)

        for s in samples {
            let positive = s.height - noiseLevel
            if positive <= hardZeroThreshold { continue }

            // Non-linear: compress big bars so they don't dominate as hard.
            let weight = Int(round(sqrt(Double(positive))))
            if weight > 0 {
                bucketWeights[s.bucket] += weight
            }
        }

        if debugLogging {
            print("🎯 Noise calibration (heights + sqrt weights):")
            print("   • sample count =", samples.count)
            print("   • max height =", maxHeight)
            print("   • trimmed-count used for noise =", noiseSlice.count)
            print("   • noiseLevelRaw =", noiseLevelRaw, "→ noiseLevel used =", noiseLevel)
            print("   • hardZeroThreshold =", hardZeroThreshold)

            print("🎨 Bucket weights (sqrt heights):", bucketWeights)
            print("   • column counts:", bucketColumnCount)
            print("   • hour ranges per bucket:")
            let labels = ["Night", "Morning", "Afternoon", "Evening"]
            for i in 0..<4 {
                if bucketColumnCount[i] == 0 {
                    print("     - \(labels[i]): no columns")
                } else {
                    let minH = bucketMinHour[i]
                    let maxH = bucketMaxHour[i]
                    print(String(format: "     - %@: %.2f–%.2f", labels[i], minH, maxH))
                }
            }

            print("📊 Per-column heights (hour → h → adj → weight):")
            for s in samples.sorted(by: { $0.hour < $1.hour }) {
                let positive = s.height - noiseLevel
                let weight = positive > hardZeroThreshold
                    ? Int(round(sqrt(Double(positive))))
                    : 0
                print(String(format: "   • h≈%.2f -> h %3d px, adj %3d, w %3d",
                             s.hour, s.height, max(0, positive), weight))
            }
        }

        let totalWeight = bucketWeights.reduce(0, +)
        guard totalWeight > 0 else {
            if debugLogging {
                print("❌ After noise removal, no bar heights left.")
            }
            return .failure(AnalyzeError.noBarPixels)
        }

        // Map weights proportionally to totalMinutes.
        var minutes = bucketWeights.map { weight -> Int in
            Int(round(Double(weight) / Double(totalWeight) * Double(totalMinutes)))
        }

        // Fix rounding so the sum equals totalMinutes.
        let diff = totalMinutes - minutes.reduce(0, +)
        if diff != 0,
           let idx = minutes.indices.max(by: { minutes[$0] < minutes[$1] }) {
            minutes[idx] += diff
        }

        if debugLogging {
            print("⏱ Final bucket minutes:", minutes,
                  "sum =", minutes.reduce(0, +),
                  "expected total =", totalMinutes)
            let labels = ["Night", "Morning", "Afternoon", "Evening"]
            for i in 0..<4 {
                let pct = Double(minutes[i]) / Double(totalMinutes) * 100.0
                print(String(format: "   • %@: %d min (%.1f%%)", labels[i], minutes[i], pct))
            }
        }

        let usage = DayPartUsage(
            night: minutes[0],
            morning: minutes[1],
            afternoon: minutes[2],
            evening: minutes[3]
        )

        return .success(usage)
    }

    // Very rough "blue bar" detection tuned for the Social graph color.
    private static func isBarBluePixel(a: UInt8, r: UInt8, g: UInt8, b: UInt8) -> Bool {
        if a < 10 { return false }

        let blue = Int(b)
        let red = Int(r)
        let green = Int(g)

        // Basic heuristic: "noticeably more blue than red/green"
        if blue < 60 { return false }
        if blue < red + 20 { return false }
        if blue < green + 15 { return false }

        return true
    }
}
