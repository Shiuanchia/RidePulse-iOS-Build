import ActivityKit
import WidgetKit
import SwiftUI

private func speedColor(for speed: Int) -> Color {
    if speed >= 90 {
        return Color(red: 0.98, green: 0.75, blue: 0.14) // Amber #FBBF24
    } else if speed >= 60 {
        return Color(red: 0.13, green: 0.83, blue: 0.93) // Cyan #22D3EE
    } else {
        return Color(red: 0.20, green: 0.83, blue: 0.60) // Emerald #34D399
    }
}

private func statusSymbol(for state: RidePulseActivityAttributes.ContentState) -> String {
    if !state.inCall {
        return "location.fill"
    }
    if state.isPttMode {
        return state.isPttPressed ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right"
    }
    return state.isMuted ? "mic.slash.fill" : "waveform"
}

private func statusTint(for state: RidePulseActivityAttributes.ContentState) -> Color {
    if !state.inCall {
        return Color(red: 0.02, green: 0.71, blue: 0.83) // Cyan
    }
    if state.isPttMode {
        return state.isPttPressed
            ? Color(red: 0.96, green: 0.25, blue: 0.37) // Rose transmitting
            : Color(red: 0.96, green: 0.62, blue: 0.04) // Amber PTT standby
    }
    return state.isMuted
        ? Color(red: 0.96, green: 0.25, blue: 0.37) // Rose muted
        : Color(red: 0.06, green: 0.73, blue: 0.51) // Emerald open mic
}

private func compactModeLabel(for state: RidePulseActivityAttributes.ContentState) -> String {
    if !state.inCall {
        return "定位"
    }
    if state.isPttMode {
        return state.isPttPressed ? "發話" : "PTT"
    }
    return state.isMuted ? "靜音" : "通話"
}

struct RidePulseLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RidePulseActivityAttributes.self) { context in
            // Lock Screen / Notification Banner Live Activity UI
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(statusTint(for: context.state).opacity(0.2))
                        .frame(width: 46, height: 46)
                    Image(systemName: statusSymbol(for: context.state))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(statusTint(for: context.state))
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusTint(for: context.state))
                            .frame(width: 8, height: 8)
                        Text(context.state.statusText)
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                    Text(context.state.peerName.isEmpty ? "RidePulse 背景持續運行中" : context.state.peerName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if context.state.isSharingLocation && context.state.speedKmh > 10 {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(context.state.speedKmh)")
                            .font(.system(size: 30, weight: .black, design: .monospaced))
                            .foregroundColor(speedColor(for: context.state.speedKmh))
                            .monospacedDigit()
                        Text("km/h")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color.white.opacity(0.75))
                    }
                } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.isSharingLocation ? "📡 GPS" : "🎧 語音")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundColor(.cyan)
                        Text("點此回地圖")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.65))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .activityBackgroundTint(Color(red: 0.01, green: 0.03, blue: 0.09).opacity(0.92))
            .activitySystemActionForegroundColor(.cyan)
            .widgetURL(URL(string: "ridepulse://map"))

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded Dynamic Island (Long-press view)
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: statusSymbol(for: context.state))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(statusTint(for: context.state))
                        Text(compactModeLabel(for: context.state))
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(statusTint(for: context.state))
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isSharingLocation && context.state.speedKmh > 10 {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(context.state.speedKmh)")
                                .font(.system(size: 26, weight: .black, design: .monospaced))
                                .foregroundColor(speedColor(for: context.state.speedKmh))
                                .monospacedDigit()
                            Text("km/h")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary)
                        }
                        .padding(.trailing, 4)
                    } else {
                        Text(context.state.isSharingLocation ? "GPS 定位中" : "語音連線中")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.cyan)
                            .padding(.trailing, 4)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.statusText)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text(context.state.peerName.isEmpty ? "點擊返回車隊地圖" : context.state.peerName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                // Compact Dynamic Island Left Side: Voice / GPS Status
                HStack(spacing: 4) {
                    Image(systemName: statusSymbol(for: context.state))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(statusTint(for: context.state))
                    Text(compactModeLabel(for: context.state))
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundColor(statusTint(for: context.state))
                }
            } compactTrailing: {
                // Compact Dynamic Island Right Side: Live Speed (> 10 km/h) or Standby Dot
                if context.state.isSharingLocation && context.state.speedKmh > 10 {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(context.state.speedKmh)")
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundColor(speedColor(for: context.state.speedKmh))
                            .monospacedDigit()
                        Text("km")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Color.white.opacity(0.75))
                    }
                } else {
                    Image(systemName: context.state.isSharingLocation ? "location.north.line.fill" : "headphones")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.cyan)
                }
            } minimal: {
                if context.state.isSharingLocation && context.state.speedKmh > 10 {
                    Text("\(context.state.speedKmh)")
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .foregroundColor(speedColor(for: context.state.speedKmh))
                        .monospacedDigit()
                } else {
                    Image(systemName: statusSymbol(for: context.state))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(statusTint(for: context.state))
                }
            }
            .widgetURL(URL(string: "ridepulse://map"))
            .keylineTint(statusTint(for: context.state))
        }
    }
}

@main
struct RidePulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        RidePulseLiveActivityWidget()
    }
}
