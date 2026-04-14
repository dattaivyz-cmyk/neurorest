import SwiftUI

struct RestInsightView: View {
    let result: RestInsightResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {

                Text("NeuroRest")
                    .font(.largeTitle).bold()

                Text(result.dateLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                card(title: "Core profile") {
                    Text(result.profileTitle).font(.headline)
                    Text(result.profileBody).font(.body)
                        .padding(.top, 4)
                }

                if let t = result.modifierTitle, let b = result.modifierBody {
                    card(title: "Timing signal") {
                        Text(t).font(.headline)
                        Text(b).font(.body)
                            .padding(.top, 4)
                    }
                }

                card(title: "One experiment today") {
                    Text(result.experimentTitle).font(.headline)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(result.experimentSteps.indices, id: \.self) { i in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1).").font(.subheadline).bold()
                                Text(result.experimentSteps[i]).font(.body)
                            }
                        }
                    }
                    .padding(.top, 8)
                }

                // Optional debug section during development
                #if DEBUG
                card(title: "Debug") {
                    Text(result.debugSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                #endif

                Spacer(minLength: 24)
            }
            .padding()
        }
    }

    private func card<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption)
                .foregroundStyle(.secondary)

            content()
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
    }
}
