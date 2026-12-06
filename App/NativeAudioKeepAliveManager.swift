import Foundation
import AVFoundation
import MediaPlayer

final class NativeAudioKeepAliveManager {
    static let shared = NativeAudioKeepAliveManager()

    var onRemoteMicToggle: (() -> Void)?
    var onAudioInterruptionEnded: (() -> Void)?

    private var silentPlayer: AVAudioPlayer?
    private var isKeepAliveActive = false
    private var commandsConfigured = false

    private init() {
        observeAudioNotifications()
    }

    func updateKeepAliveState(
        inCall: Bool,
        isMuted: Bool,
        isPttMode: Bool,
        isPttPressed: Bool,
        peerName: String,
        isSharingLocation: Bool,
        speedKmh: Int
    ) {
        let shouldKeepAlive = inCall || isSharingLocation
        if shouldKeepAlive {
            activateSessionAndPlayerIfNeeded()
            configureRemoteCommandsIfNeeded()
            updateNowPlayingCenter(
                inCall: inCall,
                isMuted: isMuted,
                isPttMode: isPttMode,
                isPttPressed: isPttPressed,
                peerName: peerName,
                speedKmh: speedKmh
            )
        } else {
            stopKeepAlive()
        }
    }

    private func activateSessionAndPlayerIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playAndRecord,
                mode: .voiceChat,
                options: [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker, .mixWithOthers]
            )
            try session.setActive(true, options: [])
        } catch {
            // Fallback to playback mix if microphone permission not yet granted
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true, options: [])
        }

        if silentPlayer == nil {
            let wavData = Self.makeSubAudibleWavData(durationSeconds: 4)
            silentPlayer = try? AVAudioPlayer(data: wavData)
            silentPlayer?.numberOfLoops = -1
            silentPlayer?.volume = 0.015
            silentPlayer?.prepareToPlay()
        }

        if let player = silentPlayer, !player.isPlaying {
            player.play()
        }
        isKeepAliveActive = true
    }

    private func stopKeepAlive() {
        isKeepAliveActive = false
        silentPlayer?.stop()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func configureRemoteCommandsIfNeeded() {
        guard !commandsConfigured else { return }
        commandsConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.togglePlayPauseCommand.isEnabled = true
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true

        let triggerToggle: (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { [weak self] _ in
            DispatchQueue.main.async {
                self?.onRemoteMicToggle?()
            }
            return .success
        }

        center.togglePlayPauseCommand.addTarget(handler: triggerToggle)
        center.playCommand.addTarget(handler: triggerToggle)
        center.pauseCommand.addTarget(handler: triggerToggle)
        center.nextTrackCommand.addTarget(handler: triggerToggle)
    }

    private func updateNowPlayingCenter(
        inCall: Bool,
        isMuted: Bool,
        isPttMode: Bool,
        isPttPressed: Bool,
        peerName: String,
        speedKmh: Int
    ) {
        var title: String
        if inCall {
            if isPttMode {
                title = isPttPressed ? "🔴 PTT 發話中" : "🟢 PTT 待命中"
            } else {
                title = isMuted ? "🔇 通話靜音中" : "🎙️ 雙向對講中"
            }
            if !peerName.isEmpty {
                title += " · \(peerName)"
            }
        } else {
            title = "📡 RidePulse 背景定位運行中"
        }

        let subtitle = speedKmh > 10 ? "目前時速 \(speedKmh) km/h" : "RidePulse 車隊即時定位對講"

        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: subtitle,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0
        ]
    }

    private func observeAudioNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
    }

    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeVal = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeVal) else {
            return
        }

        if type == .ended && isKeepAliveActive {
            activateSessionAndPlayerIfNeeded()
            DispatchQueue.main.async { [weak self] in
                self?.onAudioInterruptionEnded?()
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        if isKeepAliveActive {
            silentPlayer?.play()
        }
    }

    private static func makeSubAudibleWavData(durationSeconds: Int) -> Data {
        let sampleRate = 8000
        let totalSamples = sampleRate * max(1, durationSeconds)
        let byteRate = sampleRate * 2
        let dataSize = totalSamples * 2
        let totalSize = 36 + dataSize

        var data = Data(capacity: 44 + dataSize)

        func appendASCII(_ s: String) {
            data.append(contentsOf: s.utf8)
        }
        func appendUInt32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendUInt16(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendInt16(_ v: Int16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32(UInt32(totalSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32(16)
        appendUInt16(1) // PCM
        appendUInt16(1) // Mono
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(byteRate))
        appendUInt16(2)
        appendUInt16(16)
        appendASCII("data")
        appendUInt32(UInt32(dataSize))

        for i in 0..<totalSamples {
            let angle = 2.0 * Double.pi * 32.0 * Double(i) / Double(sampleRate)
            let sample = Int16(sin(angle) * 18.0)
            appendInt16(sample)
        }
        return data
    }
}
