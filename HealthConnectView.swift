//
//  HealthConnectView.swift
//  NeuroRest
//

import SwiftUI

struct HealthConnectView: View {

    @EnvironmentObject var health: HealthManager

    var body: some View {
        VStack(spacing: 20) {

            Text("Connect to Apple Health")
                .font(.largeTitle).bold()
                .padding(.top)

            Text("We read steps, sleep, and heart rate to personalize insights. You control what we can access.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal)

            Button(action: {
                Task {
                    await health.requestAuthorization()
                }
            }) {
                Text(health.isAuthorized ? "Connected ✓" : "Connect Health")
            }
            .buttonStyle(.borderedProminent)
            .disabled(health.isAuthorized)

            Spacer()

            Button("Continue") { }
                .disabled(!health.isAuthorized)
                .padding(.bottom, 40)
        }
        .padding()
    }
}
