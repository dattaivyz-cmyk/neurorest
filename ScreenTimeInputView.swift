import SwiftUI
import PhotosUI
import UIKit

struct ScreenTimeInputView: View {

    @Environment(\.dismiss) private var dismiss

    // Main Screen Time screenshot
    @State private var pickedItem: PhotosPickerItem? = nil
    @State private var summary: ScreenTimeSummary? = nil
    @State private var isAnalyzing: Bool = false
    @State private var errorMessage: String? = nil
    @State private var showMainFirstAlert: Bool = false

    // Social-only screenshot
    @State private var socialPickedItem: PhotosPickerItem? = nil
    @State private var socialUsage: DayPartUsage? = nil
    @State private var isAnalyzingSocial: Bool = false
    @State private var socialErrorMessage: String? = nil
    @State private var storedInsight: RestInsightStored? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {

                VStack(alignment: .leading, spacing: 6) {
                    Text("Screen Time Upload")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("Add screenshots to generate your NeuroRest snapshot.")
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)

                // Main picker
                groupCard(title: "Screen Time - By Categories", subtitle: "Open Screen Time → Tap Apps & Website Activity → Choose a day you want to analyze → Tap Show Categories → Take Screenshot and Upload.") {
                    PhotosPicker(selection: $pickedItem, matching: .images, photoLibrary: .shared()) {
                        buttonLabel("Select Screentime Screenshot")
                    }

                    statusBlock(isAnalyzing: isAnalyzing,
                                errorMessage: errorMessage,
                                summary: summary)
                }

                // Social picker
                groupCard(
                    title: "Social Breakdown",
                    subtitle: "From Screen Time categories, tap Social, Take Screenshot and Upload."
                ) {

                    if summary == nil {
                        // Show a normal button (NOT a PhotosPicker) so it doesn't dim
                        Button {
                            showMainFirstAlert = true
                        } label: {
                            buttonLabel("Select Social Screenshot")
                        }
                    } else {
                        // Once main summary exists, allow picking the social screenshot
                        PhotosPicker(selection: $socialPickedItem, matching: .images, photoLibrary: .shared()) {
                            buttonLabel("Select Social Screenshot")
                        }
                    }

                    socialStatusBlock()
                }
                .alert("Upload Main Screen Time first", isPresented: $showMainFirstAlert) {
                    Button("OK", role: .cancel) { }
                } message: {
                    Text("NeuroRest needs the main Screen Time screenshot (with categories) before it can interpret the Social breakdown graph.")
                }

                Button(action: saveAndClose) {
                    Text("Save & Continue")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(canSave ? Color.nrBrand : Color.gray.opacity(0.35))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(!canSave)

                Spacer(minLength: 12)
            }
            .padding(16)
        }
        .task(id: pickedItem) {
            guard let item = pickedItem else { return }
            await analyzePickedItem(item)
        }
        .task(id: socialPickedItem) {
            guard let item = socialPickedItem else { return }
            await analyzeSocialPickedItem(item)
        }
    }

    private var canSave: Bool {
        summary != nil &&
        socialUsage != nil &&
        !isAnalyzing &&
        !isAnalyzingSocial
    }

    // MARK: - UI Helpers

    private func groupCard<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
            Text(subtitle)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundColor(.secondary)

            content()
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func buttonLabel(_ text: String, secondary: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(secondary ? Color.nrBrand.opacity(0.25) : Color.nrBrand)
            .foregroundColor(secondary ? Color.nrBrand : .white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func statusBlock(isAnalyzing: Bool, errorMessage: String?, summary: ScreenTimeSummary?) -> some View {
        Group {
            if isAnalyzing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Analyzing screenshot...")
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                }
            } else if let errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
            } else if let summary {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Detected categories:")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))

                    ForEach(summary.categories) { cat in
                        HStack {
                            Text(cat.name)
                            Spacer()
                            Text(formatMinutes(cat.minutes))
                                .fontWeight(.semibold)
                        }
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                    }
                }
            } else {
                Text("No screenshot analyzed yet.")
                    .foregroundColor(.secondary)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func socialStatusBlock() -> some View {
        Group {
            if isAnalyzingSocial {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Analyzing Social graph...")
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                }
            } else if let socialErrorMessage {
                Text(socialErrorMessage)
                    .foregroundColor(.red)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
            } else if let usage = socialUsage {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Detected Social usage:")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))

                    row("Night (12-6am)", "\(usage.night) min")
                    row("Morning (6-12pm)", "\(usage.morning) min")
                    row("Afternoon (12-6pm)", "\(usage.afternoon) min")
                    row("Evening (6-12am)", "\(usage.evening) min")
                }
            } else {
                Text("No Social screenshot analyzed yet.")
                    .foregroundColor(.secondary)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ left: String, _ right: String) -> some View {
        HStack {
            Text(left)
            Spacer()
            Text(right).fontWeight(.semibold)
        }
        .font(.system(size: 13, weight: .regular, design: .rounded))
    }

    // MARK: - Actions (your original logic unchanged)

    private func analyzePickedItem(_ item: PhotosPickerItem) async {
        await MainActor.run {
            isAnalyzing = true
            errorMessage = nil
            summary = nil
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                await MainActor.run {
                    self.isAnalyzing = false
                    self.errorMessage = "Could not read image data."
                }
                return
            }

            ScreenTimeAnalyzer.shared.analyze(image: image) { result in
                DispatchQueue.main.async {
                    self.isAnalyzing = false
                    switch result {
                    case .success(let parsed):
                        self.summary = parsed
                        self.errorMessage = nil
                    case .failure:
                        self.summary = nil
                        self.errorMessage = "Couldn’t detect Screen Time numbers. Please try another screenshot."
                    }
                }
            }
        } catch {
            await MainActor.run {
                self.isAnalyzing = false
                self.errorMessage = "Failed to load image from Photos."
                self.summary = nil
            }
        }
    }

    private func analyzeSocialPickedItem(_ item: PhotosPickerItem) async {
        await MainActor.run {
            isAnalyzingSocial = true
            socialErrorMessage = nil
            socialUsage = nil
        }

        guard let summary = summary,
              let socialCategory = summary.categories.first(where: {
                  $0.name.lowercased().contains("social")
              }) else {
            await MainActor.run {
                self.isAnalyzingSocial = false
                self.socialErrorMessage = "Need Social total from main Screen Time first."
            }
            return
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                await MainActor.run {
                    self.isAnalyzingSocial = false
                    self.socialErrorMessage = "Could not read image data."
                }
                return
            }

            SocialGraphAnalyzer.shared.analyze(
                image: image,
                totalMinutes: socialCategory.minutes
            ) { result in
                DispatchQueue.main.async {
                    self.isAnalyzingSocial = false
                    switch result {
                    case .success(let usage):
                        self.socialUsage = usage
                        self.socialErrorMessage = nil
                    case .failure:
                        self.socialUsage = nil
                        self.socialErrorMessage = "Couldn’t analyze Social graph. Please try a clearer screenshot."
                    }
                }
            }
        } catch {
            await MainActor.run {
                self.isAnalyzingSocial = false
                self.socialErrorMessage = "Failed to load Social image from Photos."
                self.socialUsage = nil
            }
        }
    }

    private func saveAndClose() {
        guard let summary = summary else { return }

        let topName = summary.categories.max(by: { $0.minutes < $1.minutes })?.name ?? ""
        let topGroup = mapTopCategoryGroup(from: topName)

        let socialTotal = summary.categories.first(where: { $0.name.lowercased().contains("social") })?.minutes ?? 0
        let dayParts = socialUsage ?? .empty

        let stepsForNow = 0
        let onboarding = OnboardingSignals(
            tendsToFeelTiredAtNight: false,
            feelsWorseAfterPhoneUse: false
        )

        let insight = RestProfileEngine.shared.makeInsight(
            dateLabel: "Last upload",
            topCategory: topGroup,
            steps: stepsForNow,
            socialTotalMinutes: socialTotal,
            socialDayParts: dayParts,
            onboarding: onboarding,
            upload: nil
        )

        let storedInsight = RestInsightStored(
            dateLabel: insight.dateLabel,
            profileTitle: insight.profileTitle,
            profileBody: insight.profileBody,
            modifierTitle: insight.modifierTitle,
            modifierBody: insight.modifierBody,
            experimentTitle: insight.experimentTitle,
            experimentSteps: insight.experimentSteps
        )

        ScreenTimeStore.shared.save(
            summary: summary,
            socialUsage: socialUsage,
            insight: storedInsight
        )

        dismiss()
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

private extension Color {
    static let nrBrand = Color(red: 0.06, green: 0.42, blue: 0.40)
}
