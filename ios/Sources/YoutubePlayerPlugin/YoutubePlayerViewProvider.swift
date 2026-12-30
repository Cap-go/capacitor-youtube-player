import Foundation
import UIKit
import WebKit

#if canImport(CapgoNativeSurfaceCore)
import CapgoNativeSurfaceCore
#elseif canImport(CapgoCapacitorNativeSurface)
import CapgoCapacitorNativeSurface
#endif

#if canImport(CapgoNativeSurfaceCore) || canImport(CapgoCapacitorNativeSurface)

/// Mode B (`NativeViewProvider`) host for scroll-linked inline YouTube embeds.
///
/// Hosts a genuine `WKWebView` running the official YouTube IFrame Player API inside a
/// `@capgo/capacitor-native-surface` container (`same-layer` by default) so inline YouTube
/// players scroll naturally inside DOM feeds and stay beneath headers/modals while remaining
/// compliant with YouTube IFrame API Terms of Service.
final class YoutubePlayerViewProvider: NSObject, NativeViewProvider {
    static let providerViewType = "youtube-player"

    let viewType: String = YoutubePlayerViewProvider.providerViewType

    private weak var plugin: YoutubePlayerPlugin?
    @MainActor private(set) var webViewsBySurfaceId: [String: WKWebView] = [:]
    @MainActor private var eventBridgesBySurfaceId: [String: YoutubePlayerEventBridge] = [:]
    /// Surfaces asked to pause; replayed on `playerReady` in case the page had not loaded its script yet.
    @MainActor private var pendingPauses: Set<String> = []

    init(plugin: YoutubePlayerPlugin) {
        self.plugin = plugin
        super.init()
    }

    @MainActor
    func createView(surfaceId: String, options: [String: String]) -> UIView {
        if let existing = webViewsBySurfaceId[surfaceId] {
            destroyView(surfaceId: surfaceId, view: existing)
        }

        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        if let plugin = plugin {
            let eventBridge = YoutubePlayerEventBridge(plugin: plugin, playerId: surfaceId)
            configuration.userContentController.add(eventBridge, name: YoutubePlayerPlugin.eventHandlerName)
            eventBridgesBySurfaceId[surfaceId] = eventBridge
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.scrollView.isScrollEnabled = false
        webView.backgroundColor = .black
        webView.isOpaque = false
        webViewsBySurfaceId[surfaceId] = webView

        let videoId = options["videoId"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !videoId.isEmpty {
            let pageOrigin = resolvePageOrigin(options: options)
            let playerVars = Self.buildPlayerVars(options: options, videoId: videoId, origin: pageOrigin)
            let playerVarsJSON = (try? JSONSerialization.data(withJSONObject: playerVars))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            let html = YoutubePlayerHTML.document(
                videoId: videoId,
                playerId: surfaceId,
                playerVarsJSON: playerVarsJSON,
                origin: pageOrigin,
                eventHandlerName: YoutubePlayerPlugin.eventHandlerName
            )
            webView.loadHTMLString(html, baseURL: YoutubePlayerReferer.baseURL(forOrigin: pageOrigin))
        }

        return webView
    }

    @MainActor
    func destroyView(surfaceId: String, view: UIView) {
        let tracked = webViewsBySurfaceId.removeValue(forKey: surfaceId)
        eventBridgesBySurfaceId.removeValue(forKey: surfaceId)
        pendingPauses.remove(surfaceId)

        let webView = tracked ?? (view as? WKWebView)
        if let webView = webView {
            webView.configuration.userContentController.removeScriptMessageHandler(
                forName: YoutubePlayerPlugin.eventHandlerName
            )
            webView.stopLoading()
            webView.loadHTMLString("", baseURL: nil)
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
            webView.removeFromSuperview()
        }
    }

    /// Destroys every tracked player. The shared registry keeps the provider alive after the plugin is gone.
    @MainActor
    func destroyAll() {
        for (surfaceId, webView) in webViewsBySurfaceId {
            destroyView(surfaceId: surfaceId, view: webView)
        }
    }

    @MainActor
    func pauseAll() {
        for surfaceId in webViewsBySurfaceId.keys {
            pendingPauses.insert(surfaceId)
            requestPause(surfaceId: surfaceId)
        }
    }

    @MainActor
    func playerDidBecomeReady(surfaceId: String) {
        if pendingPauses.remove(surfaceId) != nil {
            requestPause(surfaceId: surfaceId)
        }
    }

    @MainActor
    private func requestPause(surfaceId: String) {
        webViewsBySurfaceId[surfaceId]?.evaluateJavaScript("if (window.requestPause) { requestPause(); }") { _, _ in }
    }

    static func buildPlayerVars(options: [String: String], videoId: String, origin: String) -> [String: Any] {
        var playerVars: [String: Any] = [
            "playsinline": 1,
            "enablejsapi": 1,
            "controls": isFalsy(options["controls"]) ? 0 : 1,
            "autoplay": isTruthy(options["autoplay"]) ? 1 : 0,
            "showinfo": 0,
            "rel": 0,
            "modestbranding": 1,
            "origin": origin
        ]

        if isTruthy(options["loop"]) {
            playerVars["loop"] = 1
            if !videoId.isEmpty {
                playerVars["playlist"] = videoId
            }
        }

        if isTruthy(options["mute"]) {
            playerVars["mute"] = 1
        }

        if let rawStart = options["startSeconds"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           let parsedStart = Double(rawStart),
           parsedStart.isFinite,
           parsedStart >= 0,
           let start = Int(exactly: floor(parsedStart)) {
            playerVars["start"] = start
        }

        return playerVars
    }

    private func resolvePageOrigin(options: [String: String]) -> String {
        if let explicitOrigin = options["origin"], YoutubePlayerReferer.isValidReferer(explicitOrigin) {
            return YoutubePlayerReferer.pageOrigin(configured: explicitOrigin)
        }
        return plugin?.youtubePlayerPageOrigin() ?? YoutubePlayerReferer.defaultReferer
    }

    private static func isTruthy(_ value: String?) -> Bool {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        return trimmed == "1" || trimmed == "true"
    }

    private static func isFalsy(_ value: String?) -> Bool {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        return trimmed == "0" || trimmed == "false"
    }
}

#endif
