//
//  NeuroRestApp.swift
//  NeuroRest
//

import SwiftUI

@main
struct NeuroRestApp: App {

    @AppStorage("didOnboard") var didOnboard: Bool = false
    @StateObject var health = HealthManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(health)
        }
    }
}

struct RootView: View {

    @AppStorage("didOnboard") var didOnboard: Bool = false
    @EnvironmentObject var health: HealthManager

    var body: some View {
        Group {
            if !didOnboard {
                // NEW: Static intro page (no questions)
                WelcomeIntroView()

            } else if !health.isAuthorized {
                // Existing screen - do not change
                HealthConnectView()

            } else {
                InsightsView()
            }
        }
        .onAppear {
            health.checkAuthorization()
        }
    }
}
