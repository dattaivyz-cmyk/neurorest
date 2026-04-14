import SwiftUI

struct OnboardingView: View {
    @State private var step: Int = 0
    @State private var answers: [OnboardingAnswer] = []
    @AppStorage("didOnboard") private var didOnboard = false

    // Replace these with the exact questions/options from your Figma
    private let questions = [
        "How is your daily energy?",
        "What’s your biggest drain?",
        "After scrolling you usually feel...",
        "What's one goal you'd like to improve?"
    ]

    private let options: [[String]] = [
        ["Low energy", "Balanced", "High energy"],
        ["Social media", "Gaming", "Work / Stress", "Noise"],
        ["Tired", "Relaxed", "Overloaded"],
        ["Sleep better", "Focus more", "Use phone less"]
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                HStack {
                    Text("Onboarding")
                        .font(.headline)
                    Spacer()
                    Text("\(step + 1)/\(questions.count)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Text(questions[step])
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)

                Spacer(minLength: 8)

                VStack(spacing: 12) {
                    ForEach(options[step], id: \.self) { opt in
                        QuestionOptionButton(title: opt) {
                            recordAnswer(opt)
                        }
                    }
                }
                .padding(.horizontal)

                Spacer()

                // Skip or back controls
                HStack {
                    if step > 0 {
                        Button("Back") {
                            step -= 1
                        }
                    }
                    Spacer()
                    Button(step == questions.count - 1 ? "Finish" : "Next") {
                        if step < questions.count - 1 {
                            step += 1
                        } else {
                            finishOnboarding()
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 16)
            }
            .padding()
            .navigationBarHidden(true)
        }
    }

    private func recordAnswer(_ answer: String) {
        let entry = OnboardingAnswer(questionIndex: step, answer: answer)
        // replace existing for same step
        answers.removeAll { $0.questionIndex == step }
        answers.append(entry)

        // auto-advance to next
        if step < questions.count - 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                step += 1
            }
        } else {
            finishOnboarding()
        }
    }

    private func finishOnboarding() {
        OnboardingStore.shared.save(answers)
        didOnboard = true
    }
}
