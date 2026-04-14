import SwiftUI

struct InsightsView: View {

    @EnvironmentObject var health: HealthManager

    // Stored outputs from ScreenTimeStore
    @State private var storedSocialUsage: DayPartUsage? = nil
    @State private var storedInsight: RestInsightStored? = nil

    // Health metrics (nil means "not loaded yet")
    @State private var steps: Double? = nil
    @State private var sleepHours: Double? = nil

    // Screen Time
    @State private var screenSummary: ScreenTimeSummary? = nil
    @State private var isPresentingScreenTimeSheet: Bool = false

    // Subtle animation drivers
    @State private var animStepsProgress: Double = 0
    @State private var animSleepProgress: Double = 0
    @State private var animCategoryProgress: [String: Double] = [:]
    @State private var animSocialProgress: [String: Double] = [:]

    // MARK: - Key fix: pick the day we align health to
    private var alignedDayForHealth: Date? {
        // 1) Prefer the date parsed from the currently loaded summary (from OCR)
        if let d = screenSummary?.dataDate { return d }

        // 2) Otherwise, prefer the stored summary's parsed date
        if let d = ScreenTimeStore.shared.load()?.summary.dataDate { return d }

        // 3) Last resort: timestamp when saved
        if let ts = ScreenTimeStore.shared.load()?.timestamp { return ts }

        return nil
    }

    // MARK: - Derived display helpers

    private var snapshotDateLabel: String {
        guard let stored = ScreenTimeStore.shared.load() else { return "No upload yet" }

        let d = screenSummary?.dataDate ?? stored.summary.dataDate ?? stored.timestamp
        return "Snapshot - \(prettyDate(d))"
    }

    private var hasScreenTime: Bool {
        guard let summary = screenSummary else { return false }
        return !summary.categories.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {

                // Header
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your Last NeuroRest")
                        .font(NRText.pageTitle)
                    Text(snapshotDateLabel)
                        .font(NRText.caption)
                        .foregroundColor(.nrTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 10)

                // Upload button - TOP
                Button {
                    isPresentingScreenTimeSheet = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.viewfinder")
                            .font(.system(size: 16, weight: .semibold))
                        Text(hasScreenTime ? "Update Screen Time Screenshot" : "Upload Screen Time Screenshot")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.nrBrand)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(.bottom, 4)

                // HEALTH
                NRCard(title: "Health", icon: "heart.text.square") {
                    VStack(spacing: 14) {
                        MetricRow(
                            label: "Sleep",
                            valueText: sleepHoursText,
                            progress: animSleepProgress
                        )

                        MetricRow(
                            label: "Steps",
                            valueText: stepsText,
                            progress: animStepsProgress
                        )

                        Text("Goals - 9,000 steps, 8h sleep")
                            .font(NRText.caption)
                            .foregroundColor(.nrTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                // SCREEN TIME (single place only)
                NRCard(title: "Screen Time", icon: "iphone") {
                    if let summary = screenSummary, !summary.categories.isEmpty {
                        VStack(spacing: 12) {
                            ForEach(summary.categories) { cat in
                                let minutes = cat.minutes
                                let label = formatMinutes(minutes)
                                let p = animCategoryProgress[cat.name] ?? 0

                                BarRow(
                                    title: cat.name,
                                    rightText: label,
                                    progress: p
                                )
                            }
                        }
                    } else {
                        Text("No Screen Time screenshot analyzed yet.")
                            .font(NRText.body)
                            .foregroundColor(.nrTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                // SOCIAL USAGE
                if let usage = storedSocialUsage, usage.total > 0 {
                    NRCard(title: "Social Usage", icon: "chart.bar.xaxis") {
                        VStack(spacing: 12) {
                            SocialBarRow(title: "Night (12-6am)", minutes: usage.night, progress: animSocialProgress["Night"] ?? 0)
                            SocialBarRow(title: "Morning (6-12pm)", minutes: usage.morning, progress: animSocialProgress["Morning"] ?? 0)
                            SocialBarRow(title: "Afternoon (12-6pm)", minutes: usage.afternoon, progress: animSocialProgress["Afternoon"] ?? 0)
                            SocialBarRow(title: "Evening (6-12am)", minutes: usage.evening, progress: animSocialProgress["Evening"] ?? 0)
                        }
                    }
                }

                // BRAIN PROFILE
                NRCard(title: "Brain Profile", icon: "brain.head.profile") {
                    if let insight = storedInsight {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(insight.profileTitle)
                                .font(NRText.sectionEmphasis)

                            Text(insight.profileBody)
                                .font(NRText.body)
                                .foregroundColor(.nrTextSecondary)

                            if let modTitle = insight.modifierTitle,
                               let modBody = insight.modifierBody {
                                Divider().overlay(Color.nrHairline)

                                Text(modTitle)
                                    .font(NRText.sectionEmphasis)

                                Text(modBody)
                                    .font(NRText.body)
                                    .foregroundColor(.nrTextSecondary)
                            }

                            Divider().overlay(Color.nrHairline)

                            Text("One thing to try today")
                                .font(NRText.sectionTitle)

                            Text(insight.experimentTitle)
                                .font(NRText.sectionEmphasis)

                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(insight.experimentSteps.enumerated()), id: \.offset) { idx, step in
                                    HStack(alignment: .top, spacing: 10) {
                                        Text("\(idx + 1).")
                                            .font(NRText.metricValue)
                                            .foregroundColor(.nrBrand)
                                        Text(step)
                                            .font(NRText.body)
                                            .foregroundColor(.nrTextSecondary)
                                    }
                                }
                            }
                        }
                    } else {
                        Text("Upload Screen Time to generate your Brain Profile.")
                            .font(NRText.body)
                            .foregroundColor(.nrTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Spacer(minLength: 10)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Color.nrBg.ignoresSafeArea())
        .onAppear {
            loadLatestScreenTime()
            refreshHealthAlignedToLastUpload()
        }
        .sheet(isPresented: $isPresentingScreenTimeSheet,
               onDismiss: {
                   loadLatestScreenTime()
                   refreshHealthAlignedToLastUpload()
               }) {
            NavigationView {
                ScreenTimeInputView()
                    .navigationTitle("Screen Time")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    // MARK: - Computed strings

    private var stepsText: String {
        guard let steps, steps > 0 else { return "--" }
        return "\(Int(steps))"
    }

    private var sleepHoursText: String {
        guard let sleepHours, sleepHours > 0 else { return "--" }
        return String(format: "%.1f h", sleepHours)
    }

    // MARK: - Data loading

    private func loadLatestScreenTime() {
        if let stored = ScreenTimeStore.shared.load() {
            self.screenSummary = stored.summary
            self.storedSocialUsage = stored.socialUsage
            self.storedInsight = stored.insight
            animateScreenTime()
            animateSocial()
        } else {
            self.screenSummary = nil
            self.storedSocialUsage = nil
            self.storedInsight = nil
        }
    }

    // MARK: - Health alignment + recompute insight

    private func refreshHealthAlignedToLastUpload() {
        guard let stored = ScreenTimeStore.shared.load() else { return }
        guard let alignedDate = alignedDayForHealth else { return }

        // Fetch steps for aligned screenshot day
        health.fetchSteps(for: alignedDate) { value in
            DispatchQueue.main.async {
                self.steps = value
                self.animateHealth()
                self.recomputeAndStoreInsightIfPossible()
            }
        }

        // Fetch sleep aligned to same day (night before)
        health.fetchSleep(for: alignedDate) { value in
            DispatchQueue.main.async {
                self.sleepHours = value
                self.animateHealth()
                self.recomputeAndStoreInsightIfPossible()
            }
        }

        self.storedSocialUsage = stored.socialUsage
        self.storedInsight = stored.insight
    }

    private func recomputeAndStoreInsightIfPossible() {
        guard
            let stored = ScreenTimeStore.shared.load(),
            let summary = self.screenSummary,
            let stepsValue = self.steps
        else { return }

        let topName = summary.categories.max(by: { $0.minutes < $1.minutes })?.name ?? ""
        let topGroup = mapTopCategoryGroup(from: topName)

        let socialTotal = summary.categories.first(where: { $0.name.lowercased().contains("social") })?.minutes ?? 0
        let dayParts = stored.socialUsage ?? .empty

        let onboarding = OnboardingSignals(
            tendsToFeelTiredAtNight: false,
            feelsWorseAfterPhoneUse: false
        )

        let labelDate = summary.dataDate ?? alignedDayForHealth ?? stored.timestamp
        let label = prettyDate(labelDate)

        let insight = RestProfileEngine.shared.makeInsight(
            dateLabel: label,
            topCategory: topGroup,
            steps: Int(stepsValue),
            socialTotalMinutes: socialTotal,
            socialDayParts: dayParts,
            onboarding: onboarding,
            upload: nil
        )

        let newStoredInsight = RestInsightStored(
            dateLabel: insight.dateLabel,
            profileTitle: insight.profileTitle,
            profileBody: insight.profileBody,
            modifierTitle: insight.modifierTitle,
            modifierBody: insight.modifierBody,
            experimentTitle: insight.experimentTitle,
            experimentSteps: insight.experimentSteps
        )

        ScreenTimeStore.shared.updateInsight(newStoredInsight)
        self.storedInsight = newStoredInsight
        self.storedSocialUsage = stored.socialUsage
    }

    // MARK: - Animations

    private func animateHealth() {
        let stepGoal = 9000.0
        let sleepGoal = 8.0

        let stepsValue = steps ?? 0
        let sleepValue = sleepHours ?? 0

        withAnimation(.easeInOut(duration: 0.8)) {
            animStepsProgress = min(max(stepsValue / stepGoal, 0), 1)
            animSleepProgress = min(max(sleepValue / sleepGoal, 0), 1)
        }
    }

    private func animateScreenTime() {
        guard let summary = screenSummary else { return }
        let maxMinutes = Double(summary.categories.map(\.minutes).max() ?? 1)

        withAnimation(.easeInOut(duration: 0.9)) {
            for c in summary.categories {
                animCategoryProgress[c.name] = Double(c.minutes) / maxMinutes
            }
        }
    }

    private func animateSocial() {
        guard let usage = storedSocialUsage else { return }

        let items: [(String, Int)] = [
            ("Night", usage.night),
            ("Morning", usage.morning),
            ("Afternoon", usage.afternoon),
            ("Evening", usage.evening)
        ]
        let maxVal = Double(items.map(\.1).max() ?? 1)

        withAnimation(.easeInOut(duration: 0.9)) {
            for (k, v) in items {
                animSocialProgress[k] = Double(v) / maxVal
            }
        }
    }

    // MARK: - Helpers

    private func prettyDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        return f.string(from: date)
    }

    private func mapTopCategoryGroup(from name: String) -> TopCategoryGroup {
        let n = name.lowercased()
        if n.contains("social") { return .social }
        if n.contains("entertainment") { return .entertainment }
        if n.contains("productivity") || n.contains("finance") { return .productivity }
        if n.contains("education") { return .education }
        if n.contains("creativity") { return .creativity }
        if n.contains("utility") || n.contains("utilities") { return .utilities }
        return .other
    }

    private func formatMinutes(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }
}

// MARK: - Calm UI components + styles

private enum NRText {
    static let pageTitle: Font = .system(size: 34, weight: .bold, design: .rounded)
    static let sectionTitle: Font = .system(size: 16, weight: .semibold, design: .rounded)
    static let sectionEmphasis: Font = .system(size: 18, weight: .semibold, design: .rounded)
    static let metricLabel: Font = .system(size: 14, weight: .medium, design: .rounded)
    static let metricValue: Font = .system(size: 17, weight: .semibold, design: .rounded)
    static let body: Font = .system(size: 15, weight: .regular, design: .rounded)
    static let caption: Font = .system(size: 12, weight: .regular, design: .rounded)
}

private extension Color {
    static let nrBrand = Color(red: 0.06, green: 0.42, blue: 0.40)
    static let nrBg = Color(.systemBackground)
    static let nrCard = Color(.secondarySystemBackground)
    static let nrTextSecondary = Color.secondary
    static let nrHairline = Color.white.opacity(0.08)
}

private struct NRCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundColor(.nrBrand)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(NRText.sectionEmphasis)
            }

            content
        }
        .padding(16)
        .background(Color.nrCard)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.nrHairline, lineWidth: 1)
        )
    }
}

private struct MetricRow: View {
    let label: String
    let valueText: String
    let progress: Double

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(label)
                    .font(NRText.metricLabel)
                    .foregroundColor(.nrTextSecondary)
                Spacer()
                Text(valueText)
                    .font(NRText.metricValue)
            }

            ProgressView(value: progress)
                .tint(.nrBrand)
        }
    }
}

private struct BarRow: View {
    let title: String
    let rightText: String
    let progress: Double

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                    .font(NRText.metricLabel)
                    .foregroundColor(.nrTextSecondary)
                Spacer()
                Text(rightText)
                    .font(NRText.metricValue)
            }

            ProgressView(value: progress)
                .tint(.nrBrand)
        }
    }
}

private struct SocialBarRow: View {
    let title: String
    let minutes: Int
    let progress: Double

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                    .font(NRText.metricLabel)
                    .foregroundColor(.nrTextSecondary)
                Spacer()
                Text("\(minutes) min")
                    .font(NRText.metricValue)
            }

            ProgressView(value: progress)
                .tint(.nrBrand.opacity(0.85))
        }
    }
}
