import JavaScriptCore
import XCTest
@testable import YoutubePlayerPlugin

/// Runs the generated player script against a stubbed `YT.Player`.
class YoutubePlayerHTMLScriptTests: XCTestCase {
    func testPlayerHTMLReplaysPauseRequestedBeforeReady() throws {
        let html = YoutubePlayerHTML.document(
            videoId: "M7lc1UVf-VE",
            playerId: "yt-player",
            playerVarsJSON: "{}",
            origin: "https://localhost",
            eventHandlerName: YoutubePlayerPlugin.eventHandlerName
        )
        let scriptStart = try XCTUnwrap(html.range(of: "<script>"))
        let scriptEnd = try XCTUnwrap(html.range(of: "</script>", range: scriptStart.upperBound..<html.endIndex))
        let context = try XCTUnwrap(JSContext())
        context.exceptionHandler = { _, exception in
            XCTFail("JavaScript exception: \(exception?.toString() ?? "unknown")")
        }
        context.evaluateScript("""
        var window = this;
        var commands = [];
        var playerEvents;
        var YT = {
            Player: function(elementId, config) {
                playerEvents = config.events;
                this.pauseVideo = function() { commands.push('pause'); };
                this.playVideo = function() { commands.push('play'); };
            }
        };
        """)
        context.evaluateScript(String(html[scriptStart.upperBound..<scriptEnd.lowerBound]))

        context.evaluateScript("onYouTubeIframeAPIReady(); requestPause();")
        XCTAssertEqual(context.evaluateScript("commands.join()")?.toString(), "")
        XCTAssertEqual(context.evaluateScript("window.pauseRequested")?.toBool(), true)

        context.evaluateScript("playerEvents.onReady({});")
        XCTAssertEqual(context.evaluateScript("commands.join()")?.toString(), "pause")
        XCTAssertEqual(context.evaluateScript("window.pauseRequested")?.toBool(), false)

        XCTAssertEqual(context.evaluateScript("executePlayerCommand('playVideo').success")?.toBool(), true)
        XCTAssertEqual(context.evaluateScript("commands.join()")?.toString(), "pause,play")
    }
}
