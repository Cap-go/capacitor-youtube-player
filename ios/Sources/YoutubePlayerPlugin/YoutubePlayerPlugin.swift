import Foundation
import Capacitor
import WebKit
import UIKit

/**
 * YouTube Player Plugin for Capacitor
 * Uses WKWebView with the YouTube IFrame Player API for inline overlay playback on iOS.
 */
@objc(YoutubePlayerPlugin)
public class YoutubePlayerPlugin: CAPPlugin, CAPBridgedPlugin {
    static let eventHandlerName = "capgoYoutubePlayer"
    private let pluginVersion: String = "9.0.1"
    public let identifier = "YoutubePlayerPlugin"
    public let jsName = "YoutubePlayer"
    
    // Store player instances by playerId
    private var players: [String: PlayerInstance] = [:]
    private var eventBridges: [String: YoutubePlayerEventBridge] = [:]
    private var backgroundObserver: NSObjectProtocol?
    
    // Structure to hold player information
    private struct PlayerInstance {
        let containerView: UIView
        let webView: WKWebView
        let schemeHandler: YoutubePlayerRefererURLSchemeHandler
        var frame: YoutubePlayerFrame
        var isFullscreenModal: Bool
        var modalViewController: UIViewController?
        let usesInlineFrame: Bool
    }
    
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "echo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPluginVersion", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "initialize", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "createPlayer", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setPlayerFrame", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "destroy", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "playVideo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "pauseVideo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopVideo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "seekTo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "loadVideoById", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cueVideoById", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "loadVideoByUrl", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cueVideoByUrl", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "mute", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "unMute", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "isMuted", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setVolume", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getVolume", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setSize", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPlaybackRate", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setPlaybackRate", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getAvailablePlaybackRates", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setLoop", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setShuffle", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getVideoLoadedFraction", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPlayerState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getCurrentTime", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getDuration", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getVideoUrl", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getVideoEmbedCode", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPlaylist", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPlaylistIndex", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cuePlaylist", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "loadPlaylist", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "nextVideo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "previousVideo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "playVideoAt", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "toggleFullScreen", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getPlaybackQuality", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setPlaybackQuality", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getAvailableQualityLevels", returnType: CAPPluginReturnPromise)
    ]

    public override func load() {
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pauseAllPlayersOnBackground()
        }
    }

    deinit {
        if let backgroundObserver = backgroundObserver {
            NotificationCenter.default.removeObserver(backgroundObserver)
        }
    }

    func handlePlayerEvent(playerId: String, type: String, body: [String: Any]) {
        var payload = body
        payload["playerId"] = playerId
        payload.removeValue(forKey: "type")
        notifyListeners(type, data: payload)
    }

    private func pauseAllPlayersOnBackground() {
        for playerId in players.keys {
            executeJavaScript(playerId, script: "executePlayerCommand('pauseVideo')") { _ in }
        }
    }

    private func rejectFrameError(_ error: Error, call: CAPPluginCall) {
        if let frameError = error as? YoutubePlayerFrameError {
            switch frameError {
            case .invalidPosition:
                call.reject("Player frame x and y must be finite numbers")
            case .invalidDimensions:
                call.reject("Player frame must be at least 200x200 CSS pixels")
            }
            return
        }
        call.reject("Invalid player frame")
    }

    private func teardownPlayer(playerId: String) {
        guard let existing = players.removeValue(forKey: playerId) else {
            return
        }

        existing.webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.eventHandlerName)
        existing.webView.stopLoading()
        eventBridges.removeValue(forKey: playerId)

        if existing.isFullscreenModal, let modal = existing.modalViewController {
            modal.dismiss(animated: false)
        } else {
            existing.containerView.removeFromSuperview()
        }
    }

    @objc func createPlayer(_ call: CAPPluginCall) {
        guard call.getString("videoId") != nil else {
            call.reject("Missing required parameter: videoId")
            return
        }
        guard call.getObject("playerFrame") != nil else {
            call.reject("Missing required parameter: playerFrame")
            return
        }
        initialize(call)
    }

    @objc func setPlayerFrame(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }

        do {
            let frame = try YoutubePlayerFrame(
                x: CGFloat(call.getDouble("x") ?? 0),
                y: CGFloat(call.getDouble("y") ?? 0),
                width: CGFloat(call.getDouble("width") ?? Double(YoutubePlayerFrame.minimumDimension)),
                height: CGFloat(call.getDouble("height") ?? Double(YoutubePlayerFrame.minimumDimension))
            )

            DispatchQueue.main.async { [weak self] in
                guard let self = self, var playerInstance = self.players[playerId] else {
                    call.reject("Player not found")
                    return
                }
                guard playerInstance.usesInlineFrame else {
                    call.reject("setPlayerFrame requires an inline player created with playerFrame")
                    return
                }

                self.applyInlineFrame(frame, to: &playerInstance)
                self.players[playerId] = playerInstance

                call.resolve([
                    "result": [
                        "method": "setPlayerFrame",
                        "value": [
                            "x": frame.x,
                            "y": frame.y,
                            "width": frame.width,
                            "height": frame.height
                        ]
                    ]
                ])
            }
        } catch {
            rejectFrameError(error, call: call)
        }
    }

    /// Stores the inline frame and applies it unless the player is shown in the fullscreen modal.
    /// While fullscreen, the container is the modal's root view and must keep filling the screen
    /// (apps call setPlayerFrame on every resize, e.g. a fold/unfold); the stored frame is
    /// restored when fullscreen is exited.
    private func applyInlineFrame(_ frame: YoutubePlayerFrame, to playerInstance: inout PlayerInstance) {
        playerInstance.frame = frame
        guard !playerInstance.isFullscreenModal else {
            return
        }
        playerInstance.containerView.frame = frame.cgRect
        playerInstance.webView.frame = playerInstance.containerView.bounds
    }

    /// Fullscreen modal hosting `playerView` edge to edge, plus a close button pinned to the safe area
    /// so it never sits under the notch, the Dynamic Island or a foldable's cover-screen camera, and
    /// follows fold/unfold and rotation through Auto Layout. Without it a fullscreen player could not
    /// be left from the UI at all.
    private func makeFullscreenViewController(hosting playerView: UIView, onClose: @escaping () -> Void) -> UIViewController {
        let viewController = UIViewController()
        viewController.modalPresentationStyle = .fullScreen
        let rootView = UIView()
        rootView.backgroundColor = .black
        viewController.view = rootView

        playerView.frame = rootView.bounds
        playerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        rootView.addSubview(playerView)

        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: "xmark")
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.6)
        configuration.baseForegroundColor = .white
        let closeButton = UIButton(configuration: configuration, primaryAction: UIAction { _ in onClose() })
        closeButton.accessibilityLabel = "Close video"
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        rootView.addSubview(closeButton)
        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: rootView.safeAreaLayoutGuide.topAnchor, constant: 8),
            closeButton.leadingAnchor.constraint(equalTo: rootView.safeAreaLayoutGuide.leadingAnchor, constant: 8),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        return viewController
    }

    /// Close button handler: inline players go back to their inline frame, legacy fullscreen
    /// players (which have no inline frame) are destroyed.
    private func closeFullscreen(playerId: String) {
        guard let playerInstance = players[playerId], playerInstance.isFullscreenModal else {
            return
        }
        if playerInstance.usesInlineFrame {
            exitInlineFullscreen(playerId: playerId) {}
            return
        }
        teardownPlayer(playerId: playerId)
        notifyListeners("fullscreenChange", data: ["playerId": playerId, "isFullscreen": false])
    }

    private func exitInlineFullscreen(playerId: String, completion: @escaping () -> Void) {
        guard var playerInstance = players[playerId], playerInstance.isFullscreenModal,
              let modalViewController = playerInstance.modalViewController else {
            completion()
            return
        }
        playerInstance.isFullscreenModal = false
        playerInstance.modalViewController = nil
        players[playerId] = playerInstance
        modalViewController.dismiss(animated: true) { [weak self] in
            guard let self = self else { return }
            // Only reparent the player that was dismissed: a new player may have been created
            // under the same id while the modal was animating out. In that case just drop the stale view.
            guard let restored = self.players[playerId], restored.containerView === playerInstance.containerView else {
                playerInstance.containerView.removeFromSuperview()
                completion()
                return
            }
            // Use the latest stored frame: the app may have re-synced it (fold, rotation) while fullscreen.
            restored.containerView.removeFromSuperview()
            restored.containerView.autoresizingMask = []
            restored.containerView.frame = restored.frame.cgRect
            restored.webView.frame = restored.containerView.bounds
            self.bridge?.viewController?.view.addSubview(restored.containerView)
            self.notifyListeners("fullscreenChange", data: ["playerId": playerId, "isFullscreen": false])
            completion()
        }
    }

    @objc func echo(_ call: CAPPluginCall) {
        let value = call.getString("value") ?? ""
        call.resolve(["value": value])
    }

    @objc func getPluginVersion(_ call: CAPPluginCall) {
        call.resolve(["version": self.pluginVersion])
    }

    @objc func initialize(_ call: CAPPluginCall) {
        guard let videoId = call.getString("videoId"),
              let playerId = call.getString("playerId") else {
            call.reject("Missing required parameters: videoId and playerId")
            return
        }

        // Set cookies if provided
        if let cookies = call.getString("cookies") {
            setCookies(cookies) { [weak self] success in
                if !success {
                    print("Warning: Failed to set some cookies")
                }
                self?.createPlayer(call: call, playerId: playerId, videoId: videoId)
            }
        } else {
            createPlayer(call: call, playerId: playerId, videoId: videoId)
        }
    }

    private func webViewOrigin() -> String {
        guard let url = bridge?.webView?.url, let scheme = url.scheme, let host = url.host else {
            return "capacitor://localhost"
        }
        if let port = url.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    private func youtubeRefererValue() -> String {
        let configuredReferer = getConfig().getString("refererHeader", YoutubePlayerRefererURLSchemeHandler.defaultReferer)
        if YoutubePlayerRefererURLSchemeHandler.isValidReferer(configuredReferer) {
            return configuredReferer!
        }
        return YoutubePlayerRefererURLSchemeHandler.defaultReferer
    }

    private func youtubeRequestProxyScript() -> String {
        let scheme = YoutubePlayerRefererURLSchemeHandler.scheme
        return """
        (function() {
            var proxyScheme = '\(scheme)';
            function shouldProxyHost(hostname) {
                if (!hostname) { return false; }
                var host = hostname.toLowerCase();
                var roots = ['youtube.com', 'youtube-nocookie.com', 'youtu.be', 'googlevideo.com', 'ytimg.com', 'gstatic.com'];
                for (var i = 0; i < roots.length; i++) {
                    var root = roots[i];
                    if (host === root || host.endsWith('.' + root)) { return true; }
                }
                return false;
            }
            function toProxyUrl(url) {
                try {
                    var absolute = new URL(url, document.baseURI);
                    if (absolute.protocol !== 'https:' && absolute.protocol !== 'http:') { return url; }
                    if (!shouldProxyHost(absolute.hostname)) { return url; }
                    var href = absolute.href;
                    if (absolute.protocol === 'https:') {
                        href = proxyScheme + ':' + href.slice('https:'.length);
                    } else if (absolute.protocol === 'http:') {
                        href = proxyScheme + ':' + href.slice('http:'.length);
                    }
                    return href;
                } catch (error) {
                    return url;
                }
            }
            var iframeProto = HTMLIFrameElement.prototype;
            var srcDescriptor = Object.getOwnPropertyDescriptor(iframeProto, 'src');
            if (srcDescriptor && srcDescriptor.set) {
                Object.defineProperty(iframeProto, 'src', {
                    configurable: true,
                    enumerable: true,
                    get: srcDescriptor.get,
                    set: function(value) { srcDescriptor.set.call(this, toProxyUrl(value)); }
                });
            }
            var originalSetAttribute = Element.prototype.setAttribute;
            Element.prototype.setAttribute = function(name, value) {
                if (this.tagName === 'IFRAME' && name && name.toLowerCase() === 'src' && typeof value === 'string') {
                    originalSetAttribute.call(this, name, toProxyUrl(value));
                    return;
                }
                originalSetAttribute.call(this, name, value);
            };
        })();
        """
    }

    private func buildPlayerHTML(videoId: String, playerId: String, playerVarsJSON: String, origin: String) -> String {
        let escapedVideoId = escapeJavaScript(videoId)
        let escapedPlayerId = escapeJavaScript(playerId)
        let escapedOrigin = escapeJavaScript(origin)
        let scheme = YoutubePlayerRefererURLSchemeHandler.scheme
        return """
        <!DOCTYPE html>
        <html>
        <head>
            <base href="\(scheme)://www.youtube.com/">
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
            <meta name="referrer" content="strict-origin-when-cross-origin">
            <style>
                body, html {
                    margin: 0;
                    padding: 0;
                    width: 100%;
                    height: 100%;
                    background-color: #000;
                    overflow: hidden;
                }
                #player {
                    width: 100%;
                    height: 100%;
                }
            </style>
        </head>
        <body>
            <div id="player"></div>
            <script>\(youtubeRequestProxyScript())</script>
            <script src="/iframe_api"></script>
            <script>
                var player;
                var timeUpdateInterval;
                window.playerReady = false;
                var playerId = '\(escapedPlayerId)';

                function postEvent(type, data) {
                    var payload = data || {};
                    payload.type = type;
                    payload.playerId = playerId;
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(Self.eventHandlerName)) {
                        window.webkit.messageHandlers.\(Self.eventHandlerName).postMessage(payload);
                    }
                }

                function startTimeUpdates() {
                    stopTimeUpdates();
                    timeUpdateInterval = setInterval(function() {
                        if (player && player.getCurrentTime) {
                            postEvent('currentTimeChange', { currentTime: player.getCurrentTime() });
                        }
                    }, 250);
                }

                function stopTimeUpdates() {
                    if (timeUpdateInterval) {
                        clearInterval(timeUpdateInterval);
                        timeUpdateInterval = null;
                    }
                }

                function onYouTubeIframeAPIReady() {
                    var vars = \(playerVarsJSON);
                    if (!vars.origin) {
                        vars.origin = '\(escapedOrigin)';
                    }
                    player = new YT.Player('player', {
                        // The proxied embed document has the proxy scheme origin. The widget only accepts
                        // messages whose origin equals `host`, so both must use the proxy scheme.
                        host: '\(scheme)://www.youtube.com',
                        videoId: '\(escapedVideoId)',
                        playerVars: vars,
                        events: {
                            'onReady': onPlayerReady,
                            'onStateChange': onPlayerStateChange,
                            'onError': onPlayerError,
                            'onPlaybackRateChange': onPlaybackRateChange
                        }
                    });
                }

                function onPlayerReady(event) {
                    window.playerReady = true;
                    postEvent('playerReady', {});
                }

                function onPlayerStateChange(event) {
                    postEvent('playerStateChange', { state: event.data });
                    if (event.data === YT.PlayerState.PLAYING) {
                        startTimeUpdates();
                    } else {
                        stopTimeUpdates();
                    }
                }

                function onPlayerError(event) {
                    postEvent('playerError', { code: event.data });
                }

                function onPlaybackRateChange(event) {
                    postEvent('playbackRateChange', { playbackRate: event.data });
                }

                function executePlayerCommand(command, ...args) {
                    try {
                        if (!window.playerReady || !player) {
                            return { success: false, error: 'Player not ready' };
                        }
                        let result = player[command](...args);
                        if ((command === 'getVideoEmbedCode' || command === 'getVideoUrl') && typeof result === 'string') {
                            // The widget host is the proxy scheme; return URLs that work outside the plugin.
                            result = result.split('\(scheme)://').join('https://');
                        }
                        return { success: true, value: result };
                    } catch (error) {
                        return { success: false, error: error.message };
                    }
                }
            </script>
        </body>
        </html>
        """
    }

    private func createPlayer(call: CAPPluginCall, playerId: String, videoId: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if call.getObject("playerFrame") == nil {
                self.createLegacyFullscreenPlayer(call: call, playerId: playerId, videoId: videoId)
                return
            }

            self.createInlinePlayer(call: call, playerId: playerId, videoId: videoId)
        }
    }

    private func createLegacyFullscreenPlayer(call: CAPPluginCall, playerId: String, videoId: String) {
        teardownPlayer(playerId: playerId)

        var playerVars: [String: Any] = [
            "playsinline": 0,
            "controls": 1,
            "showinfo": 0,
            "rel": 0,
            "modestbranding": 1
        ]

        if let userPlayerVars = call.getObject("playerVars") {
            for (key, value) in userPlayerVars {
                playerVars[key] = value
            }
        }

        let autoplay = call.getBool("autoplay") ?? false
        playerVars["autoplay"] = autoplay ? 1 : 0

        let playerVarsJSON = (try? JSONSerialization.data(withJSONObject: playerVars))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        let origin = playerVars["origin"] as? String ?? webViewOrigin()
        let referer = youtubeRefererValue()
        let playerHTML = buildPlayerHTML(
            videoId: videoId,
            playerId: playerId,
            playerVarsJSON: playerVarsJSON,
            origin: origin
        )
        let schemeHandler = YoutubePlayerRefererURLSchemeHandler(referer: referer, playerHTML: playerHTML)

        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = false
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: YoutubePlayerRefererURLSchemeHandler.scheme)

        let eventBridge = YoutubePlayerEventBridge(plugin: self, playerId: playerId)
        configuration.userContentController.add(eventBridge, name: Self.eventHandlerName)
        eventBridges[playerId] = eventBridge

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.scrollView.isScrollEnabled = false
        webView.backgroundColor = .black

        let playerViewController = makeFullscreenViewController(hosting: webView) { [weak self] in
            self?.closeFullscreen(playerId: playerId)
        }

        webView.load(URLRequest(url: YoutubePlayerRefererURLSchemeHandler.playerPageURL()))

        let placeholderFrame = try! YoutubePlayerFrame(x: 0, y: 0, width: 640, height: 360)
        let playerInstance = PlayerInstance(
            containerView: webView,
            webView: webView,
            schemeHandler: schemeHandler,
            frame: placeholderFrame,
            isFullscreenModal: true,
            modalViewController: playerViewController,
            usesInlineFrame: false
        )
        players[playerId] = playerInstance

        bridge?.viewController?.present(playerViewController, animated: true) {
            call.resolve([
                "playerReady": true,
                "player": playerId
            ])
        }
    }

    private func createInlinePlayer(call: CAPPluginCall, playerId: String, videoId: String) {
        teardownPlayer(playerId: playerId)

        do {
            let frame = try YoutubePlayerFrame.from(
                playerFrame: call.getObject("playerFrame"),
                playerSize: call.getObject("playerSize")
            )

            var playerVars: [String: Any] = [
                "playsinline": 1,
                "controls": 1,
                "showinfo": 0,
                "rel": 0,
                "modestbranding": 1,
                "enablejsapi": 1,
                "origin": webViewOrigin()
            ]

            if let userPlayerVars = call.getObject("playerVars") {
                for (key, value) in userPlayerVars {
                    playerVars[key] = value
                }
            }

            let autoplay = call.getBool("autoplay") ?? false
            playerVars["autoplay"] = autoplay ? 1 : 0

            let playerVarsJSON = (try? JSONSerialization.data(withJSONObject: playerVars))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

            let origin = playerVars["origin"] as? String ?? webViewOrigin()
            let referer = youtubeRefererValue()
            let playerHTML = buildPlayerHTML(
                videoId: videoId,
                playerId: playerId,
                playerVarsJSON: playerVarsJSON,
                origin: origin
            )
            let schemeHandler = YoutubePlayerRefererURLSchemeHandler(referer: referer, playerHTML: playerHTML)

            let configuration = WKWebViewConfiguration()
            configuration.allowsInlineMediaPlayback = true
            configuration.mediaTypesRequiringUserActionForPlayback = []
            configuration.setURLSchemeHandler(schemeHandler, forURLScheme: YoutubePlayerRefererURLSchemeHandler.scheme)

            let eventBridge = YoutubePlayerEventBridge(plugin: self, playerId: playerId)
            configuration.userContentController.add(eventBridge, name: Self.eventHandlerName)
            eventBridges[playerId] = eventBridge

            let webView = WKWebView(frame: .zero, configuration: configuration)
            webView.scrollView.isScrollEnabled = false
            webView.backgroundColor = .black
            webView.isOpaque = false

            let containerView = UIView(frame: frame.cgRect)
            containerView.backgroundColor = .black
            containerView.clipsToBounds = true
            webView.frame = containerView.bounds
            webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            containerView.addSubview(webView)

            guard let parentView = bridge?.viewController?.view else {
                call.reject("Unable to attach inline player to bridge view")
                return
            }
            parentView.addSubview(containerView)

            webView.load(URLRequest(url: YoutubePlayerRefererURLSchemeHandler.playerPageURL()))

            let playerInstance = PlayerInstance(
                containerView: containerView,
                webView: webView,
                schemeHandler: schemeHandler,
                frame: frame,
                isFullscreenModal: false,
                modalViewController: nil,
                usesInlineFrame: true
            )
            players[playerId] = playerInstance

            call.resolve([
                "playerReady": true,
                "player": playerId
            ])
        } catch {
            rejectFrameError(error, call: call)
        }
    }

    private func escapeJavaScript(_ string: String) -> String {
        return string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
            .replacingOccurrences(of: "\u{08}", with: "\\b")  // backspace
            .replacingOccurrences(of: "\u{0C}", with: "\\f")  // form feed
            .replacingOccurrences(of: "\u{00}", with: "\\0")  // null
    }
    
    private func executePlayerCommandWithOptions(_ call: CAPPluginCall, playerId: String, command: String, optionsKey: String, includeOptionsInResult: Bool = true) {
        guard let options = call.getObject(optionsKey) else {
            call.reject("Missing \(optionsKey) parameter")
            return
        }
        
        guard let optionsData = try? JSONSerialization.data(withJSONObject: options),
              let optionsJSON = String(data: optionsData, encoding: .utf8) else {
            call.reject("Failed to serialize options")
            return
        }
        
        // Escape command name (internal string, but being defensive)
        let escapedCommand = escapeJavaScript(command)
        
        // optionsJSON is safe: it's produced by JSONSerialization which ensures valid JSON/JavaScript syntax
        executeJavaScript(playerId, script: "executePlayerCommand('\(escapedCommand)', \(optionsJSON))") { result in
            switch result {
            case .success:
                var resultDict: [String: Any] = [
                    "method": command,
                    "value": true
                ]
                if includeOptionsInResult {
                    resultDict["options"] = options
                }
                call.resolve([
                    "result": resultDict
                ])
            case .failure(let error):
                call.reject("Failed to execute \(command): \(error.localizedDescription)")
            }
        }
    }
    
    private func executeJavaScript(_ playerId: String, script: String, completion: @escaping (Result<Any?, Error>) -> Void) {
        // Capacitor calls plugin methods on its "bridge" queue, but WKWebView is main-thread only:
        // iOS 27 WebKit kills the app (crashDueToApplicationCallingMainThreadOnlyWebKitAPIFromBackgroundThread).
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else {
                    completion(.failure(NSError(domain: "YoutubePlayer", code: -1, userInfo: [NSLocalizedDescriptionKey: "Plugin released"])))
                    return
                }
                self.executeJavaScript(playerId, script: script, completion: completion)
            }
            return
        }

        guard let playerInstance = players[playerId] else {
            completion(.failure(NSError(domain: "YoutubePlayer", code: -1, userInfo: [NSLocalizedDescriptionKey: "Player not found"])))
            return
        }
        
        playerInstance.webView.evaluateJavaScript(script) { result, error in
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.success(result))
            }
        }
    }
    
    // MARK: - Plugin Methods
    
    @objc func destroy(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let playerInstance = self.players[playerId] else {
                call.reject("Player not found")
                return
            }

            playerInstance.webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.eventHandlerName)
            self.eventBridges.removeValue(forKey: playerId)

            if playerInstance.isFullscreenModal, let modalViewController = playerInstance.modalViewController {
                modalViewController.dismiss(animated: true) {
                    self.players.removeValue(forKey: playerId)
                    call.resolve([
                        "result": [
                            "method": "destroy",
                            "value": true
                        ]
                    ])
                }
            } else {
                playerInstance.containerView.removeFromSuperview()
                self.players.removeValue(forKey: playerId)
                call.resolve([
                    "result": [
                        "method": "destroy",
                        "value": true
                    ]
                ])
            }
        }
    }
    
    @objc func playVideo(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('playVideo')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "playVideo",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to play video: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func pauseVideo(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('pauseVideo')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "pauseVideo",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to pause video: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func stopVideo(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('stopVideo')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "stopVideo",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to stop video: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func seekTo(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let seconds = call.getDouble("seconds") ?? 0
        let allowSeekAhead = call.getBool("allowSeekAhead") ?? true
        
        // Numeric and boolean values don't need escaping - they're safe to interpolate directly
        executeJavaScript(playerId, script: "executePlayerCommand('seekTo', \(seconds), \(allowSeekAhead))") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "seekTo",
                        "value": true,
                        "seconds": seconds,
                        "allowSeekAhead": allowSeekAhead
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to seek: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func loadVideoById(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executePlayerCommandWithOptions(call, playerId: playerId, command: "loadVideoById", optionsKey: "options")
    }
    
    @objc func cueVideoById(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executePlayerCommandWithOptions(call, playerId: playerId, command: "cueVideoById", optionsKey: "options")
    }
    
    @objc func loadVideoByUrl(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executePlayerCommandWithOptions(call, playerId: playerId, command: "loadVideoByUrl", optionsKey: "options")
    }
    
    @objc func cueVideoByUrl(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executePlayerCommandWithOptions(call, playerId: playerId, command: "cueVideoByUrl", optionsKey: "options")
    }
    
    @objc func mute(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('mute')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "mute",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to mute: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func unMute(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('unMute')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "unMute",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to unmute: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func isMuted(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('isMuted')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let isMuted = resultDict?["value"] as? Bool ?? false
                call.resolve([
                    "result": [
                        "method": "isMuted",
                        "value": isMuted
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get mute status: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func setVolume(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let volume = call.getInt("volume") ?? 50
        
        executeJavaScript(playerId, script: "executePlayerCommand('setVolume', \(volume))") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "setVolume",
                        "value": volume
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to set volume: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getVolume(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getVolume')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let volume = resultDict?["value"] as? Int ?? 50
                call.resolve([
                    "result": [
                        "method": "getVolume",
                        "value": volume
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get volume: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func setSize(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }

        let width = call.getInt("width") ?? 640
        let height = call.getInt("height") ?? 360

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            guard let playerInstance = self.players[playerId], playerInstance.usesInlineFrame else {
                call.resolve([
                    "result": [
                        "method": "setSize",
                        "value": [
                            "width": width,
                            "height": height
                        ]
                    ]
                ])
                return
            }

            do {
                let currentFrame = playerInstance.frame
                let frame = try YoutubePlayerFrame(
                    x: currentFrame.x,
                    y: currentFrame.y,
                    width: CGFloat(width),
                    height: CGFloat(height)
                )

                var updatedInstance = playerInstance
                self.applyInlineFrame(frame, to: &updatedInstance)
                self.players[playerId] = updatedInstance

                call.resolve([
                    "result": [
                        "method": "setSize",
                        "value": [
                            "width": frame.width,
                            "height": frame.height
                        ]
                    ]
                ])
            } catch {
                self.rejectFrameError(error, call: call)
            }
        }
    }
    
    @objc func getPlaybackRate(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getPlaybackRate')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let rate = resultDict?["value"] as? Double ?? 1.0
                call.resolve([
                    "result": [
                        "method": "getPlaybackRate",
                        "value": rate
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get playback rate: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func setPlaybackRate(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let rate = call.getDouble("suggestedRate") ?? 1.0
        
        executeJavaScript(playerId, script: "executePlayerCommand('setPlaybackRate', \(rate))") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "setPlaybackRate",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to set playback rate: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getAvailablePlaybackRates(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getAvailablePlaybackRates')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let rates = resultDict?["value"] as? [Double] ?? [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
                call.resolve([
                    "result": [
                        "method": "getAvailablePlaybackRates",
                        "value": rates
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get available playback rates: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func setLoop(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let loop = call.getBool("loopPlaylists") ?? false
        
        executeJavaScript(playerId, script: "executePlayerCommand('setLoop', \(loop))") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "setLoop",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to set loop: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func setShuffle(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let shuffle = call.getBool("shufflePlaylist") ?? false
        
        executeJavaScript(playerId, script: "executePlayerCommand('setShuffle', \(shuffle))") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "setShuffle",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to set shuffle: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getVideoLoadedFraction(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getVideoLoadedFraction')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let fraction = resultDict?["value"] as? Double ?? 0.0
                call.resolve([
                    "result": [
                        "method": "getVideoLoadedFraction",
                        "value": fraction
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get video loaded fraction: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getPlayerState(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getPlayerState')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let state = resultDict?["value"] as? Int ?? -1
                call.resolve([
                    "result": [
                        "method": "getPlayerState",
                        "value": state
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get player state: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getCurrentTime(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getCurrentTime')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let time = resultDict?["value"] as? Double ?? 0.0
                call.resolve([
                    "result": [
                        "method": "getCurrentTime",
                        "value": time
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get current time: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getDuration(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getDuration')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let duration = resultDict?["value"] as? Double ?? 0.0
                call.resolve([
                    "result": [
                        "method": "getDuration",
                        "value": duration
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get duration: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getVideoUrl(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getVideoUrl')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let url = resultDict?["value"] as? String ?? ""
                call.resolve([
                    "result": [
                        "method": "getVideoUrl",
                        "value": url
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get video URL: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getVideoEmbedCode(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getVideoEmbedCode')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let embedCode = resultDict?["value"] as? String ?? ""
                call.resolve([
                    "result": [
                        "method": "getVideoEmbedCode",
                        "value": embedCode
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get video embed code: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getPlaylist(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getPlaylist')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let playlist = resultDict?["value"] as? [String] ?? []
                call.resolve([
                    "result": [
                        "method": "getPlaylist",
                        "value": playlist
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get playlist: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getPlaylistIndex(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getPlaylistIndex')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let index = resultDict?["value"] as? Int ?? 0
                call.resolve([
                    "result": [
                        "method": "getPlaylistIndex",
                        "value": index
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get playlist index: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func cuePlaylist(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executePlayerCommandWithOptions(call, playerId: playerId, command: "cuePlaylist", optionsKey: "playlistOptions", includeOptionsInResult: false)
    }
    
    @objc func loadPlaylist(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executePlayerCommandWithOptions(call, playerId: playerId, command: "loadPlaylist", optionsKey: "playlistOptions", includeOptionsInResult: false)
    }
    
    @objc func nextVideo(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('nextVideo')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "nextVideo",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to play next video: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func previousVideo(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('previousVideo')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "previousVideo",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to play previous video: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func playVideoAt(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let index = call.getInt("index") ?? 0
        
        executeJavaScript(playerId, script: "executePlayerCommand('playVideoAt', \(index))") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "playVideoAt",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to play video at index: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func toggleFullScreen(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        let isFullScreen = call.getBool("isFullScreen")
        let inlineFullScreen = isFullScreen ?? true

        DispatchQueue.main.async { [weak self] in
            guard let self = self, var playerInstance = self.players[playerId] else {
                call.reject("Player not found")
                return
            }

            guard playerInstance.usesInlineFrame else {
                call.resolve([
                    "result": [
                        "method": "toggleFullScreen",
                        "value": inlineFullScreen
                    ]
                ])
                return
            }

            if inlineFullScreen, !playerInstance.isFullscreenModal, let parentView = self.bridge?.viewController {
                playerInstance.containerView.removeFromSuperview()
                let modalViewController = self.makeFullscreenViewController(hosting: playerInstance.containerView) { [weak self] in
                    self?.closeFullscreen(playerId: playerId)
                }
                playerInstance.isFullscreenModal = true
                playerInstance.modalViewController = modalViewController
                self.players[playerId] = playerInstance
                parentView.present(modalViewController, animated: true) {
                    self.notifyListeners("fullscreenChange", data: ["playerId": playerId, "isFullscreen": true])
                    call.resolve([
                        "result": [
                            "method": "toggleFullScreen",
                            "value": true
                        ]
                    ])
                }
            } else if !inlineFullScreen, playerInstance.isFullscreenModal {
                self.exitInlineFullscreen(playerId: playerId) {
                    call.resolve([
                        "result": [
                            "method": "toggleFullScreen",
                            "value": false
                        ]
                    ])
                }
            } else {
                self.notifyListeners("fullscreenChange", data: ["playerId": playerId, "isFullscreen": inlineFullScreen])
                call.resolve([
                    "result": [
                        "method": "toggleFullScreen",
                        "value": inlineFullScreen
                    ]
                ])
            }
        }
    }
    
    @objc func getPlaybackQuality(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getPlaybackQuality')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let quality = resultDict?["value"] as? String ?? "default"
                call.resolve([
                    "result": [
                        "method": "getPlaybackQuality",
                        "value": quality
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get playback quality: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func setPlaybackQuality(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        guard let quality = call.getString("suggestedQuality") else {
            call.reject("Missing suggestedQuality parameter")
            return
        }
        
        let escapedQuality = escapeJavaScript(quality)
        
        executeJavaScript(playerId, script: "executePlayerCommand('setPlaybackQuality', '\(escapedQuality)')") { result in
            switch result {
            case .success:
                call.resolve([
                    "result": [
                        "method": "setPlaybackQuality",
                        "value": true
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to set playback quality: \(error.localizedDescription)")
            }
        }
    }
    
    @objc func getAvailableQualityLevels(_ call: CAPPluginCall) {
        guard let playerId = call.getString("playerId") else {
            call.reject("Missing playerId parameter")
            return
        }
        
        executeJavaScript(playerId, script: "executePlayerCommand('getAvailableQualityLevels')") { result in
            switch result {
            case .success(let value):
                let resultDict = value as? [String: Any]
                let levels = resultDict?["value"] as? [String] ?? ["default"]
                call.resolve([
                    "result": [
                        "method": "getAvailableQualityLevels",
                        "value": levels
                    ]
                ])
            case .failure(let error):
                call.reject("Failed to get available quality levels: \(error.localizedDescription)")
            }
        }
    }

    private func setCookies(_ cookieString: String, completion: @escaping (Bool) -> Void) {
        guard let webView = self.bridge?.webView else {
            completion(false)
            return
        }

        let cookieStore = webView.configuration.websiteDataStore.httpCookieStore
        let cookiePairs = cookieString.components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespaces) }

        var cookiesSet = 0
        let totalCookies = cookiePairs.filter { !$0.isEmpty }.count

        guard totalCookies > 0 else {
            completion(true)
            return
        }

        for pair in cookiePairs {
            guard !pair.isEmpty else { continue }

            let parts = pair.components(separatedBy: "=")
            guard parts.count == 2 else { continue }

            let name = parts[0].trimmingCharacters(in: .whitespaces)
            let value = parts[1].trimmingCharacters(in: .whitespaces)

            let properties: [HTTPCookiePropertyKey: Any] = [
                .name: name,
                .value: value,
                .domain: ".youtube.com",
                .path: "/",
                .secure: "TRUE"
            ]

            if let cookie = HTTPCookie(properties: properties) {
                cookieStore.setCookie(cookie) {
                    cookiesSet += 1
                    if cookiesSet == totalCookies {
                        completion(true)
                    }
                }
            } else {
                cookiesSet += 1
                if cookiesSet == totalCookies {
                    completion(totalCookies > 0)
                }
            }
        }
    }
}
