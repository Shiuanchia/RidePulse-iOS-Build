import Foundation
import ActivityKit

@MainActor
final class LiveActivityCoordinator {
    static let shared = LiveActivityCoordinator()

    private var currentActivity: Activity<RidePulseActivityAttributes>?
    private var lastUpdateAt: Date = .distantPast
    private var lastState: RidePulseActivityAttributes.ContentState?

    private init() {
        cleanupOrphanedActivities()
    }

    private func cleanupOrphanedActivities() {
        Task {
            for activity in Activity<RidePulseActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func sync(
        inCall: Bool,
        isMuted: Bool,
        isPttMode: Bool,
        isPttPressed: Bool,
        peerName: String,
        isSharingLocation: Bool,
        speedKmh: Int
    ) {
        let shouldRun = inCall || isSharingLocation
        if !shouldRun {
            stopAll()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        let statusText: String
        if inCall {
            if isPttMode {
                statusText = isPttPressed ? "無線電 PTT 發話傳送中" : "無線電 PTT 待命收聽中"
            } else {
                statusText = isMuted ? "車隊通話中 (已靜音)" : "車隊雙向連續對講中"
            }
        } else {
            statusText = speedKmh > 10 ? "車隊巡航定位中" : "背景 GPS 定位連線中"
        }

        let newState = RidePulseActivityAttributes.ContentState(
            inCall: inCall,
            isMuted: isMuted,
            isPttMode: isPttMode,
            isPttPressed: isPttPressed,
            peerName: peerName,
            isSharingLocation: isSharingLocation,
            speedKmh: max(0, speedKmh),
            statusText: statusText
        )

        let now = Date()
        let callFlagChanged = (lastState?.inCall != newState.inCall)
            || (lastState?.isMuted != newState.isMuted)
            || (lastState?.isPttMode != newState.isPttMode)
            || (lastState?.isPttPressed != newState.isPttPressed)
            || (lastState?.isSharingLocation != newState.isSharingLocation)

        if !callFlagChanged && lastState == newState {
            return
        }
        if !callFlagChanged && now.timeIntervalSince(lastUpdateAt) < 0.75 {
            return
        }

        lastState = newState
        lastUpdateAt = now

        let content = ActivityContent(state: newState, staleDate: nil)

        if let existing = currentActivity {
            Task {
                await existing.update(content)
            }
        } else {
            do {
                let attrs = RidePulseActivityAttributes(sessionTitle: "RidePulse 車隊對講定位")
                currentActivity = try Activity.request(
                    attributes: attrs,
                    content: content,
                    pushType: nil
                )
            } catch {
                // Device may have Live Activities disabled in Settings
            }
        }
    }

    func stopAll() {
        lastState = nil
        let active = currentActivity
        currentActivity = nil
        Task {
            if let active {
                await active.end(nil, dismissalPolicy: .immediate)
            }
            for item in Activity<RidePulseActivityAttributes>.activities {
                await item.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
