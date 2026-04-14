import SwiftUI

struct WelcomeIntroView: View {
    @AppStorage("didOnboard") private var didOnboard = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {

                Spacer(minLength: 12)

                // MARK: - Brand + Glow (compressed)
                // MARK: - Brand + Glow (compressed)
                ZStack {
                    // Subtle teal glow only
                    RadialGradient(
                        gradient: Gradient(colors: [
                            Color.accentColor.opacity(0.30),
                            Color.clear
                        ]),
                        center: .center,
                        startRadius: 6,
                        endRadius: 90
                    )
                    .frame(width: 140, height: 140)

                    VStack(spacing: 6) {
                        Text("NeuroRest")
                            .font(.system(size: 30, weight: .bold, design: .rounded))

                        Text("Understand how screen habits shape your mental energy - especially social scrolling, overload, and recovery.")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(1)
                            .padding(.horizontal, 24)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 4)

                // MARK: - What you learn (UNCHANGED)
                VStack(alignment: .leading, spacing: 12) {
                    Text("What NeuroRest reveals")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))

                    BulletRow(
                        title: "Social Load",
                        subtitle: "How concentrated and intense your social usage is across the day."
                    )

                    BulletRow(
                        title: "Cognitive Drain",
                        subtitle: "Patterns that often precede mental fatigue or restlessness."
                    )

                    BulletRow(
                        title: "Recovery Signals",
                        subtitle: "Steps, sleep, and heart rate context - not just screen time alone."
                    )
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color(.secondarySystemBackground))
                )
                .padding(.horizontal, 18)

                // MARK: - How it works (UNCHANGED)
                VStack(alignment: .leading, spacing: 12) {
                    Text("How it works")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 18)

                    StepRow(step: "1", title: "Connect Apple Health", subtitle: "You control exactly what we can access.")
                    StepRow(step: "2", title: "Upload Screen Time (categories)", subtitle: "Any day - we extract totals + mix.")
                    StepRow(step: "3", title: "Add Social Breakdown", subtitle: "Helps estimate when social peaks.")
                    StepRow(step: "4", title: "View your Brain Profile", subtitle: "A clear snapshot you can track over time.")
                }

                // MARK: - CTA
                Button {
                    didOnboard = true
                } label: {
                    Text("Get Started")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.accentColor)
                        )
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        // Teal accent
        .tint(Color(red: 0.00, green: 0.72, blue: 0.70))
        .accentColor(Color(red: 0.00, green: 0.72, blue: 0.70))
    }
}

// MARK: - Reusable rows (UNCHANGED)

private struct BulletRow: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundColor(.accentColor)
                .font(.system(size: 16, weight: .semibold))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
        }
    }
}

private struct StepRow: View {
    let step: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(step)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor))
                .padding(.leading, 18)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 12)
        }
        .padding(.vertical, 2)
    }
}
