import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Shared between the app target and the widget extension target.
/// This file exists identically in both source folders.
struct DriveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// One secondary sensor shown in the Live Activity row.
        struct Secondary: Codable, Hashable {
            var label: String
            var value: String
            var icon: String
        }

        var heroName: String
        var heroValue: String
        var heroUnit: String
        var heroIcon: String
        var secondaryText: String
        var isRecording: Bool
        var isAlert: Bool
        var alertText: String

        // Added for the full-size (.medium) Live Activity layout.
        // Optional so an activity started by an older build still decodes.
        /// Hero position within its gauge range, 0...1.
        var heroFraction: Double?
        /// Warning-threshold position within the gauge range, 0...1.
        var warnFraction: Double?
        /// e.g. "Alert 225°F" — the user's warning threshold for the hero.
        var warnText: String?
        /// "Normal" / "Warning" / "Critical" for the hero sensor.
        var statusText: String?
        var secondaries: [Secondary]?
        /// e.g. "No codes" or "3 codes".
        var codeText: String?
        /// e.g. "P0301 · P0420 · P2647" (empty when no codes).
        var codeDetail: String?
    }
    var carName: String
}
#endif
