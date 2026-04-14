//
//  HealthSnapshot.swift
//  NeuroRest2
//

import Foundation

/// A simple container of the latest health values the Insights Engine needs.
struct HealthSnapshot: Identifiable, Codable {

    // Use a default value AND allow override from decoder
    var id: UUID = UUID()

    /// Last night's sleep duration in hours.
    var sleepHours: Double?

    /// Steps taken today.
    var todaySteps: Double?

    /// Latest measured heart rate.
    var latestHeartRate: Double?
}
