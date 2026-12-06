import SwiftUI
import UIKit
import WebKit

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
final class RidePulseBridgeController: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    static let targetURL = URL(string: "https://map.192244.xyz/")!

    fileprivate(set) var webView: WKWebView?

    private var inCall = false
    private var isMuted = false
    private var isPttMode = false
    private var isPttPressed = false
    private var peerName = ""
    private var isSharingLocation = false
    private var speedKmh = 0

    override init() {
        super.init()
        setupCallbacks()
    }

    private func setupCallbacks() {
        NativeAudioKeepAliveManager.shared.onRemoteMicToggle = { [weak self] in
            Task { @MainActor in
                self?.evaluateJS("window.__ridepulseNativeMicTap && window.__ridepulseNativeMicTap();")
            }
        }

        NativeAudioKeepAliveManager.shared.onAudioInterruptionEnded = { [weak self] in
            Task { @MainActor in
                self?.evaluateJS("window.__ridepulseIosResumeAudio && window.__ridepulseIosResumeAudio();")
            }
        }

        NativeLocationManager.shared.onLocationFix = { [weak self] lat, lng, spd, acc in
            Task { @MainActor in
                guard let self = self else { return }
                self.speedKmh = spd
                self.pushAllNativeStates()
                let js = String(
                    format: "window.__ridepulseOnNativeIosGps && window.__ridepulseOnNativeIosGps(%.7f, %.7f, %d, %.1f);",
                    lat, lng, spd, acc
                )
                self.evaluateJS(js)
            }
        }
    }

    func makeWebView() -> WKWebView {
        if let existing = webView {
            return existing
        }

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.applicationNameForUserAgent = "Version/17.0 Mobile/15E148 Safari/604.1 RidePulseIOS/2.1.0"

        let userContent = WKUserContentController()
        let bootScript = WKUserScript(
            source: "window.__IS_RIDEPULSE_IOS_NATIVE__ = true;",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(bootScript)
        userContent.add(WeakScriptMessageHandler(delegate: self), name: "RidePulseIOS")
        config.userContentController = userContent

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 2.0/255.0, green: 6.0/255.0, blue: 23.0/255.0, alpha: 1.0)
        wv.scrollView.backgroundColor = wv.backgroundColor
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = false
        wv.navigationDelegate = self
        wv.uiDelegate = self

        self.webView = wv
        NativeLocationManager.shared.requestPermissionsUpfront()
        wv.load(URLRequest(url: Self.targetURL))
        return wv
    }

    func evaluateJS(_ script: String) {
        webView?.evaluateJavascriptSafe(script)
    }

    private func pushAllNativeStates() {
        LiveActivityCoordinator.shared.sync(
            inCall: inCall,
            isMuted: isMuted,
            isPttMode: isPttMode,
            isPttPressed: isPttPressed,
            peerName: peerName,
            isSharingLocation: isSharingLocation,
            speedKmh: speedKmh
        )
        NativeAudioKeepAliveManager.shared.updateKeepAliveState(
            inCall: inCall,
            isMuted: isMuted,
            isPttMode: isPttMode,
            isPttPressed: isPttPressed,
            peerName: peerName,
            isSharingLocation: isSharingLocation,
            speedKmh: speedKmh
        )
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "RidePulseIOS",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else {
            return
        }

        switch type {
        case "syncState":
            if let v = body["inCall"] as? Bool { inCall = v }
            if let v = body["isMuted"] as? Bool { isMuted = v }
            if let v = body["isPttMode"] as? Bool { isPttMode = v }
            if let v = body["isPttPressed"] as? Bool { isPttPressed = v }
            if let v = body["peerName"] as? String { peerName = v }
            if let v = body["isSharingLocation"] as? Bool {
                isSharingLocation = v
                NativeLocationManager.shared.setTrackingEnabled(v)
                if !v {
                    speedKmh = 0
                }
            }
            if let v = body["speedKmh"] as? Int {
                speedKmh = max(0, v)
            } else if let d = body["speedKmh"] as? Double {
                speedKmh = max(0, Int(d.rounded()))
            }
            pushAllNativeStates()

        case "updateSpeed":
            if let v = body["speedKmh"] as? Int {
                speedKmh = max(0, v)
            } else if let d = body["speedKmh"] as? Double {
                speedKmh = max(0, Int(d.rounded()))
            }
            pushAllNativeStates()

        case "openExternalUrl":
            if let urlStr = body["url"] as? String, let url = URL(string: urlStr) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }

        default:
            break
        }
    }

    // MARK: - WKNavigationDelegate
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        let scheme = (url.scheme ?? "").lowercased()
        let host = (url.host ?? "").lowercased()

        if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }

        if (host.contains("google.com") && url.path.hasPrefix("/maps"))
            || host.contains("maps.app.goo.gl")
            || host == "goo.gl" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    // MARK: - WKUIDelegate (Auto-grant WebRTC Microphone & Native Dialogs)
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.grant)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        guard let rootVC = Self.topViewController() else {
            completionHandler()
            return
        }
        let alert = UIAlertController(title: "RidePulse", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "確定", style: .default) { _ in completionHandler() })
        rootVC.present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        guard let rootVC = Self.topViewController() else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(title: "RidePulse", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "確定", style: .default) { _ in completionHandler(true) })
        rootVC.present(alert, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) else {
            return nil
        }
        var top = window.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

private extension WKWebView {
    func evaluateJavascriptSafe(_ script: String) {
        evaluateJavaScript(script, completionHandler: nil)
    }
}

struct WebContainerView: UIViewRepresentable {
    @ObservedObject var controller: RidePulseBridgeController

    func makeUIView(context: Context) -> WKWebView {
        controller.makeWebView()
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

@main
struct RidePulseApp: App {
    @StateObject private var bridge = RidePulseBridgeController()

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 2.0/255.0, green: 6.0/255.0, blue: 23.0/255.0)
                    .ignoresSafeArea()
                WebContainerView(controller: bridge)
                    .ignoresSafeArea()
            }
            .preferredColorScheme(.dark)
            .onOpenURL { _ in
                // Tapping Dynamic Island / Live Activity brings app to foreground automatically
            }
        }
    }
}
