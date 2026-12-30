import Foundation

/// Builds the HTML document that hosts the YouTube IFrame API player inside the native `WKWebView`.
/// The document is loaded with `loadHTMLString(_:baseURL:)` and a real https base URL (see `YoutubePlayerReferer`),
/// so the embed iframe at `https://www.youtube.com/embed/...` receives that origin as its Referer.
enum YoutubePlayerHTML {
    static let iframeAPIURL = "https://www.youtube.com/iframe_api"

    static func document(videoId: String, playerId: String, playerVarsJSON: String, origin: String, eventHandlerName: String) -> String {
        let escapedVideoId = escapeJavaScript(videoId)
        let escapedPlayerId = escapeJavaScript(playerId)
        let escapedOrigin = escapeJavaScript(origin)
        let safePlayerVarsJSON = escapeAngleBrackets(playerVarsJSON)
        return """
        <!DOCTYPE html>
        <html>
        <head>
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
            <script src="\(iframeAPIURL)"></script>
            <script>
                var player;
                var timeUpdateInterval;
                window.playerReady = false;
                var playerId = '\(escapedPlayerId)';

                function postEvent(type, data) {
                    var payload = data || {};
                    payload.type = type;
                    payload.playerId = playerId;
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(eventHandlerName)) {
                        window.webkit.messageHandlers.\(eventHandlerName).postMessage(payload);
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
                    var vars = \(safePlayerVarsJSON);
                    if (!vars.origin) {
                        vars.origin = '\(escapedOrigin)';
                    }
                    if (window.pauseRequested) {
                        vars.autoplay = 0;
                    }
                    player = new YT.Player('player', {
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
                    if (window.pauseRequested) {
                        window.pauseRequested = false;
                        player.pauseVideo();
                    }
                }

                function requestPause() {
                    if (window.playerReady && player) {
                        player.pauseVideo();
                    } else {
                        window.pauseRequested = true;
                    }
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
                        const result = player[command](...args);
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

    static func escapeJavaScript(_ string: String) -> String {
        let escaped = string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
            .replacingOccurrences(of: "\u{08}", with: "\\b")  // backspace
            .replacingOccurrences(of: "\u{0C}", with: "\\f")  // form feed
            .replacingOccurrences(of: "\u{00}", with: "\\0")  // null
        return escapeAngleBrackets(escaped)
    }

    /// Keeps the HTML tokenizer from seeing `</script>` or `<!--` inside string literals; the JavaScript value is unchanged.
    private static func escapeAngleBrackets(_ string: String) -> String {
        return string
            .replacingOccurrences(of: "<", with: "\\u003C")
            .replacingOccurrences(of: ">", with: "\\u003E")
    }
}
