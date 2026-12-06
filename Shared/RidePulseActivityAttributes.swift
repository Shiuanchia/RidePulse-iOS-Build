import Foundation
import ActivityKit

public struct RidePulseActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var inCall: Bool
        public var isMuted: Bool
        public var isPttMode: Bool
        public var isPttPressed: Bool
        public var peerName: String
        public var isSharingLocation: Bool
        public var speedKmh: Int
        public var statusText: String

        public init(
            inCall: Bool,
            isMuted: Bool,
            isPttMode: Bool,
            isPttPressed: Bool,
            peerName: String,
            isSharingLocation: Bool,
            speedKmh: Int,
            statusText: String
        ) {
            self.inCall = inCall
            self.isMuted = isMuted
            self.isPttMode = isPttMode
            self.isPttPressed = isPttPressed
            self.peerName = peerName
            self.isSharingLocation = isSharingLocation
            self.speedKmh = speedKmh
            self.statusText = statusText
        }
    }

    public var sessionTitle: String

    public init(sessionTitle: String = "RidePulse 車隊對講定位") {
        self.sessionTitle = sessionTitle
    }
}
