import Foundation
import ActivityKit

@MainActor
final class LiveActivityManager {
    private var activity: Activity<DriveActivityAttributes>?
    private var lastUpdate = Date.distantPast
    private var lastState: DriveActivityAttributes.ContentState?

    var isRunning: Bool { activity != nil }

    func start(carName: String, state: DriveActivityAttributes.ContentState) {
        guard activity == nil else { update(state: state, force: true); return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Kill any leftovers from a previous launch/reinstall so we never
        // stack duplicate Live Activities on the Lock Screen.
        let leftovers = Activity<DriveActivityAttributes>.activities
        Task { @MainActor in
            for old in leftovers {
                await old.end(nil, dismissalPolicy: .immediate)
            }
            let attributes = DriveActivityAttributes(carName: carName)
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(600), relevanceScore: 100)
            do {
                activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
                lastUpdate = Date()
                lastState = state
            } catch {
                activity = nil
            }
        }
    }

    /// Throttled: at most one update every 5 seconds unless forced or the
    /// alert state changed.
    func update(state: DriveActivityAttributes.ContentState, force: Bool = false) {
        guard let activity = activity else { return }
        let alertChanged = lastState?.isAlert != state.isAlert
        guard force || alertChanged || Date().timeIntervalSince(lastUpdate) >= 5 else { return }
        lastUpdate = Date()
        lastState = state
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(600), relevanceScore: 100)
        Task { await activity.update(content) }
    }

    func end(state: DriveActivityAttributes.ContentState) {
        let current = activity
        activity = nil
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            if let current {
                await current.end(content, dismissalPolicy: .after(Date().addingTimeInterval(300)))
            }
            // Sweep any duplicates too.
            for old in Activity<DriveActivityAttributes>.activities where old.id != current?.id {
                await old.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
