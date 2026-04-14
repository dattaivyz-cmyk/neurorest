import Foundation

// MARK: - Inputs

/// High-level category buckets inferred from the Screen Time "Top Categories" page.
/// Keep it broad - you can map your OCR results into these.
enum TopCategoryGroup: String, Codable, CaseIterable {
    case social
    case entertainment
    case productivity
    case education
    case creativity
    case utilities
    case other
}

/// Steps - we only need bands for rules.
enum StepBand: String, Codable {
    case low
    case normal
    case high

    static func from(steps: Int) -> StepBand {
        if steps < 4000 { return .low }
        if steps < 9000 { return .normal }
        return .high
    }
}

/// Optional onboarding flags you collect once.
/// Add more later - keep it minimal for v1.
struct OnboardingSignals: Codable, Equatable {
    var tendsToFeelTiredAtNight: Bool
    var feelsWorseAfterPhoneUse: Bool
}

/// Optional light questions at upload time (not daily).
/// Keep these optional so the app works without them.
struct UploadSignals: Codable, Equatable {
    var feltWiredAtBedtime: Bool?
    var hadTroubleFallingAsleep: Bool?
    var hadLongWorkBlock: Bool? // like 2+ hours focused work
}

// MARK: - Output


// MARK: - Profiles (5)

enum RestProfileType: String, Codable {
    case stimulationDominant        // high stimulation as main driver
    case cognitionDominant          // heavy cognitive load + low recovery signals
    case recoveryIllusion           // "rested" but actually kept arousal high
    case bodyBuffering              // movement buffered the day, mental fatigue more likely
    case stableRhythm               // balanced inputs + spread, resilient day
}

/// Modifier derived from social distribution.
/// This is NOT the profile - it shades the interpretation.
enum SocialTimingModifier: String, Codable {
    case morningSpike
    case eveningSpike
    case nightDoomscroll
    case scatteredSnacking
    case concentratedSingleBlock
    case balancedSpread
    case none
}

// MARK: - Engine

final class RestProfileEngine {

    static let shared = RestProfileEngine()
    private init() {}

    /// Primary entry point.
    func makeInsight(
        dateLabel: String,
        topCategory: TopCategoryGroup,
        steps: Int,
        socialTotalMinutes: Int,
        socialDayParts: DayPartUsage, // from SocialGraphAnalyzer
        onboarding: OnboardingSignals,
        upload: UploadSignals? = nil
    ) -> RestInsightResult {

        let stepBand = StepBand.from(steps: steps)
        let modifier = deriveSocialModifier(socialTotalMinutes: socialTotalMinutes,
                                            dayParts: socialDayParts)

        let profile = chooseProfile(topCategory: topCategory,
                                    stepBand: stepBand,
                                    socialTotalMinutes: socialTotalMinutes,
                                    modifier: modifier,
                                    onboarding: onboarding,
                                    upload: upload)

        let (profileTitle, profileBody) = profileCopy(profile: profile,
                                                      topCategory: topCategory,
                                                      stepBand: stepBand,
                                                      socialTotalMinutes: socialTotalMinutes)

        let (modifierTitle, modifierBody) = modifierCopy(modifier: modifier,
                                                         socialTotalMinutes: socialTotalMinutes,
                                                         dayParts: socialDayParts,
                                                         onboarding: onboarding)

        let (experimentTitle, experimentSteps) = experimentCopy(profile: profile,
                                                                modifier: modifier,
                                                                stepBand: stepBand,
                                                                onboarding: onboarding,
                                                                upload: upload)

        let debug = buildDebugSummary(dateLabel: dateLabel,
                                      topCategory: topCategory,
                                      steps: steps,
                                      stepBand: stepBand,
                                      socialTotalMinutes: socialTotalMinutes,
                                      dayParts: socialDayParts,
                                      modifier: modifier,
                                      profile: profile,
                                      onboarding: onboarding,
                                      upload: upload)

        return RestInsightResult(
            dateLabel: dateLabel,
            profileTitle: profileTitle,
            profileBody: profileBody,
            modifierTitle: modifierTitle,
            modifierBody: modifierBody,
            experimentTitle: experimentTitle,
            experimentSteps: experimentSteps,
            debugSummary: debug
        )
    }
}

// MARK: - Social modifier logic

private extension RestProfileEngine {

    func deriveSocialModifier(socialTotalMinutes: Int, dayParts: DayPartUsage) -> SocialTimingModifier {
        guard socialTotalMinutes > 0, dayParts.total > 0 else { return .none }

        // Shares
        let total = max(dayParts.total, 1)
        let nightShare = Double(dayParts.night) / Double(total)
        let morningShare = Double(dayParts.morning) / Double(total)
        let afternoonShare = Double(dayParts.afternoon) / Double(total)
        let eveningShare = Double(dayParts.evening) / Double(total)

        // Simple detection: one dominant block?
        let maxPart = max(dayParts.night, dayParts.morning, dayParts.afternoon, dayParts.evening)
        let dominantShare = Double(maxPart) / Double(total)

        // "Snacking" detection: usage across 3+ parts meaningfully.
        let meaningfulParts = [dayParts.night, dayParts.morning, dayParts.afternoon, dayParts.evening]
            .filter { $0 >= max(5, socialTotalMinutes / 6) } // at least 5m or ~15% of total
            .count

        // Thresholds tuned for realism, not perfection.
        if dayParts.night >= 10 && nightShare >= 0.30 { return .nightDoomscroll }
        if dayParts.evening >= 12 && eveningShare >= 0.35 { return .eveningSpike }
        if dayParts.morning >= 12 && morningShare >= 0.35 { return .morningSpike }

        if meaningfulParts >= 3 && dominantShare < 0.55 { return .scatteredSnacking }
        if dominantShare >= 0.60 { return .concentratedSingleBlock }

        return .balancedSpread
    }
}

// MARK: - Profile selection logic

private extension RestProfileEngine {

    func chooseProfile(
        topCategory: TopCategoryGroup,
        stepBand: StepBand,
        socialTotalMinutes: Int,
        modifier: SocialTimingModifier,
        onboarding: OnboardingSignals,
        upload: UploadSignals?
    ) -> RestProfileType {

        // 1) Stable rhythm: not social-dominant, steps normal/high, and social not late-heavy.
        if topCategory != .social,
           stepBand != .low,
           modifier != .nightDoomscroll,
           modifier != .eveningSpike,
           socialTotalMinutes <= 75 {
            return .stableRhythm
        }

        // 2) Stimulation dominant: social/entertainment as top OR late-heavy social pattern.
        if topCategory == .social || topCategory == .entertainment {
            if modifier == .nightDoomscroll || modifier == .eveningSpike { return .stimulationDominant }
            if stepBand == .low { return .stimulationDominant }
        }

        // 3) Cognition dominant: productivity/education + low steps, or user had long work block.
        if topCategory == .productivity || topCategory == .education {
            if stepBand == .low { return .cognitionDominant }
            if upload?.hadLongWorkBlock == true && modifier == .scatteredSnacking { return .cognitionDominant }
        }

        // 4) Recovery illusion: entertainment + normal/high steps (looks like recovery, but arousal stays high)
        if topCategory == .entertainment && (stepBand == .normal || stepBand == .high) {
            return .recoveryIllusion
        }

        // 5) Body buffering: high steps - body did its job, mental system might still be loaded.
        if stepBand == .high {
            return .bodyBuffering
        }

        // 6) Mismatch override: user explicitly feels worse after phone - interpret through that lens.
        if onboarding.feelsWorseAfterPhoneUse,
           (topCategory == .social || modifier == .scatteredSnacking || modifier == .nightDoomscroll) {
            return .stimulationDominant
        }

        // Default
        return .stableRhythm
    }
}

// MARK: - Profile copy (non-generic, neuroscience-grounded)

private extension RestProfileEngine {

    func profileCopy(
        profile: RestProfileType,
        topCategory: TopCategoryGroup,
        stepBand: StepBand,
        socialTotalMinutes: Int
    ) -> (String, String) {

        switch profile {

        case .stimulationDominant:
            return (
                "Stimulation-led day",
                """
                Your inputs for this day were high in novelty and fast reward. That pattern tends to keep the salience system (what your brain tags as important) running hot - even when you are technically resting. The result is often 'tired but alert': your body may be off, but your attention system keeps scanning.
                """
            )

        case .cognitionDominant:
            return (
                "Cognition-led load",
                """
                The day looked like sustained cognitive demand without enough state-shift signals. When thinking stays continuous, the brain does not automatically downshift - it needs a deliberate transition cue. Without one, mental fatigue shows up as irritability, shallow focus, or craving easy stimulation later.
                """
            )

        case .recoveryIllusion:
            return (
                "Recovery illusion",
                """
                Entertainment can stop work, but it often does not switch the nervous system into recovery. Many high-input activities keep prediction and attention circuits active. That can feel like rest in the moment, yet leave you less restored because the brain never got a low-demand window.
                """
            )

        case .bodyBuffering:
            return (
                "Body-buffered day",
                """
                Your movement signal was strong. That usually improves metabolic and autonomic balance, which supports recovery. If you feel off today, it is less likely a body deficit and more likely a cognitive or attentional residue - the brain stayed 'on' in smaller ways.
                """
            )

        case .stableRhythm:
            return (
                "Stable rhythm",
                """
                Nothing in the day's pattern screams 'drain'. When stimulation is not dominant and your day has normal movement, the brain is more likely to get natural state changes - brief resets that keep attention and mood steadier. This is a good baseline day to protect.
                """
            )
        }
    }
}

// MARK: - Modifier copy (social timing insights)

private extension RestProfileEngine {

    func modifierCopy(
        modifier: SocialTimingModifier,
        socialTotalMinutes: Int,
        dayParts: DayPartUsage,
        onboarding: OnboardingSignals
    ) -> (String?, String?) {

        guard modifier != .none, socialTotalMinutes > 0 else { return (nil, nil) }

        func mins(_ m: Int) -> String { "\(m)m" }

        switch modifier {

        case .morningSpike:
            return (
                "Morning spike",
                """
                A large share of social activity occurred in the morning (\(mins(dayParts.morning))). Early novelty tends to bias attention toward scanning and quick reward for the rest of the day - it can make deep work feel more effortful later because your 'baseline' becomes high-stimulus.
                """
            )

        case .eveningSpike:
            return (
                "Evening loading",
                """
                Social clustered in the evening (\(mins(dayParts.evening))). Late high-input tends to keep the arousal system elevated near bedtime, so you can feel sleepy and wired at the same time. This often shows up as shorter patience and lower-quality wind-down.
                """
            )

        case .nightDoomscroll:
            return (
                "Night-time loop risk",
                """
                Social activities extended into the night (\(mins(dayParts.night))). Night use is uniquely sticky because fatigue reduces self-control while the brain still seeks novelty. That combination can trap you in 'one more scroll' loops that cost next-day clarity disproportionately.
                """
            )

        case .scatteredSnacking:
            return (
                "Scattered micro-doses",
                """
                Social was spread across multiple parts of the day. Frequent small hits of novelty can fragment attention: each check is a context switch, and the brain pays a 're-entry cost' when returning to tasks or rest. People often underestimate this because each check feels harmless.
                """
            )

        case .concentratedSingleBlock:
            return (
                "Single-block exposure",
                """
                Social was concentrated into one main block. This is generally easier on attention than scattered checking because it reduces repeated switching. If the block is late, the risk shifts to sleep and wind-down instead of daytime focus.
                """
            )

        case .balancedSpread:
            return (
                "Balanced distribution",
                """
                Social was fairly distributed across the day. That usually means the day had natural breaks. The key risk is not total minutes - it’s whether Social replaced low-input recovery windows.
                """
            )

        case .none:
            return (nil, nil)
        }
    }
}

// MARK: - Experiments (specific, not generic "walk/no phone")

private extension RestProfileEngine {

    func experimentCopy(
        profile: RestProfileType,
        modifier: SocialTimingModifier,
        stepBand: StepBand,
        onboarding: OnboardingSignals,
        upload: UploadSignals?
    ) -> (String, [String]) {

        // We always return ONE experiment with 2-3 steps.
        // Experiments are designed to change brain state, not just "reduce usage".

        // Modifier-first overrides (timing-specific)
        switch modifier {
        case .nightDoomscroll:
            return (
                "Run a 'late-night friction' experiment",
                [
                    "Set your phone display to grayscale after 9:30pm (Accessibility - Color Filters).",
                    "Move Social apps into a single folder on page 2 (adds a micro-delay that breaks autopilot).",
                    "If you open Social after 10pm, do a 60-second 'eyes-only reset' first: look at a far point, breathe out longer than in for 6 cycles."
                ]
            )

        case .morningSpike:
            return (
                "Protect the first 20 minutes of attention",
                [
                    "Before Social activities, do one 'attention anchor': open Notes and write 3 bullet priorities for the day (takes 90 seconds).",
                    "Then allow Social, but only after you complete one 5-minute task (reply to one email, make one plan, tidy one surface).",
                    "This re-trains your brain to earn novelty after intention, not before it."
                ]
            )

        case .eveningSpike:
            return (
                "Downshift without willpower",
                [
                    "Create a 12-minute 'low-input ramp': dim lights, lower volume, and switch to a single long-form input (one song or one article, not a feed).",
                    "Delay Social until after the 12 minutes - the goal is to change nervous-system state first, not ban anything.",
                    "If you still want Social, set a single end cue (timer or brushing teeth) so you stop on a boundary."
                ]
            )

        case .scatteredSnacking:
            return (
                "Reduce context-switch cost (without reducing total minutes yet)",
                [
                    "Pick 2 check windows today (example: 12:30pm and 7:30pm) and keep Social inside them.",
                    "Outside the windows, if you feel the urge, write a 3-word note instead (example: 'check messages later').",
                    "This keeps the intention signal while preventing the brain from paying repeated 're-entry costs'."
                ]
            )

        case .concentratedSingleBlock, .balancedSpread, .none:
            break
        }

        // Profile-based experiments
        switch profile {

        case .stimulationDominant:
            return (
                "Swap stimulation type, not stimulation amount",
                [
                    "Keep your usual Social time, but replace the first 5 minutes with something slower: one long video, one article, or one music track (no feed).",
                    "When you do open Social, start with a single purpose: reply to 1 person or post 1 thing - then exit.",
                    "This shifts you from novelty-scanning to goal-directed use, which is less fatiguing."
                ]
            )

        case .cognitionDominant:
            return (
                "Create a real state transition (2-minute protocol)",
                [
                    "After your longest work block today, do a 2-minute transition: stand up, look far away, and exhale slowly for 10 breaths.",
                    "Then do a 3-minute 'closed loop': finish one small task completely (send one message, file one note).",
                    "Only after that, use any entertainment - this prevents the brain from carrying unfinished loops into rest."
                ]
            )

        case .recoveryIllusion:
            return (
                "Replace 'input rest' with 'downshift rest' for 10 minutes",
                [
                    "Keep entertainment, but insert a 10-minute downshift before it: low light + no dialogue audio (instrumental music counts).",
                    "If you want a screen, choose a single fixed-length item (one episode segment or one video), not autoplay.",
                    "This preserves leisure while giving your attention system a true low-demand window."
                ]
            )

        case .bodyBuffering:
            return (
                "Recover the mind, not the body",
                [
                    "Do a 6-minute 'cognitive offload': write the 3 things still mentally open (unfinished tasks, worries, plans).",
                    "Then pick the smallest next action for one of them (one sentence).",
                    "This reduces background load that keeps attention circuits engaged even during rest."
                ]
            )

        case .stableRhythm:
            return (
                "Protect what made the day stable (micro-guardrail)",
                [
                    "Choose one 20-minute block today to keep low-input (no feeds, no multitasking).",
                    "During that block, do a single sensory activity: shower, cook, play an instrument, or sit outside.",
                    "This is not 'less phone' - it is a deliberate recovery window that keeps the rhythm resilient."
                ]
            )
        }
    }
}

// MARK: - Debug summary

private extension RestProfileEngine {

    func buildDebugSummary(
        dateLabel: String,
        topCategory: TopCategoryGroup,
        steps: Int,
        stepBand: StepBand,
        socialTotalMinutes: Int,
        dayParts: DayPartUsage,
        modifier: SocialTimingModifier,
        profile: RestProfileType,
        onboarding: OnboardingSignals,
        upload: UploadSignals?
    ) -> String {

        let uploadBits: [String] = [
            "wiredAtBedtime=\(upload?.feltWiredAtBedtime.map(String.init) ?? "nil")",
            "troubleSleep=\(upload?.hadTroubleFallingAsleep.map(String.init) ?? "nil")",
            "longWork=\(upload?.hadLongWorkBlock.map(String.init) ?? "nil")"
        ]

        return """
        date=\(dateLabel)
        topCategory=\(topCategory.rawValue)
        steps=\(steps) band=\(stepBand.rawValue)
        socialTotal=\(socialTotalMinutes)
        socialDayParts=[night:\(dayParts.night), morning:\(dayParts.morning), afternoon:\(dayParts.afternoon), evening:\(dayParts.evening)]
        socialModifier=\(modifier.rawValue)
        chosenProfile=\(profile.rawValue)
        onboarding=[tiredAtNight:\(onboarding.tendsToFeelTiredAtNight), worseAfterPhone:\(onboarding.feelsWorseAfterPhoneUse)]
        upload=[\(uploadBits.joined(separator: ", "))]
        """
    }
}
