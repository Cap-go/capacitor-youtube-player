import XCTest
@testable import YoutubePlayerPlugin

#if canImport(CapgoNativeSurfaceCore)
import CapgoNativeSurfaceCore
#elseif canImport(CapgoCapacitorNativeSurface)
import CapgoCapacitorNativeSurface
#endif

class YoutubePlayerTests: XCTestCase {

    var plugin: YoutubePlayerPlugin!
    var implementation: YoutubePlayer!

    override func setUp() {
        super.setUp()
        plugin = YoutubePlayerPlugin()
        implementation = YoutubePlayer()
    }

    override func tearDown() {
        plugin = nil
        implementation = nil
        super.tearDown()
    }


    // MARK: - Player page origin (Referer) Tests

    func testDefaultRefererIsNotYoutube() {
        let host = URL(string: YoutubePlayerReferer.defaultReferer)?.host ?? ""
        XCTAssertEqual(YoutubePlayerReferer.defaultReferer, "https://localhost")
        XCTAssertFalse(host.hasSuffix("youtube.com"))
        XCTAssertTrue(YoutubePlayerReferer.isValidReferer(YoutubePlayerReferer.defaultReferer))
    }

    func testRefererValidation() {
        XCTAssertFalse(YoutubePlayerReferer.isValidReferer(nil))
        XCTAssertFalse(YoutubePlayerReferer.isValidReferer(""))
        XCTAssertFalse(YoutubePlayerReferer.isValidReferer("capacitor://localhost"))
        XCTAssertFalse(YoutubePlayerReferer.isValidReferer("localhost"))
        XCTAssertTrue(YoutubePlayerReferer.isValidReferer("https://capgo.app"))
        XCTAssertTrue(YoutubePlayerReferer.isValidReferer("http://localhost:3000"))
    }

    func testPageOriginUsesConfiguredOriginOnly() {
        XCTAssertEqual(YoutubePlayerReferer.pageOrigin(configured: "https://capgo.app/some/path?x=1"), "https://capgo.app")
        XCTAssertEqual(YoutubePlayerReferer.pageOrigin(configured: "HTTPS://Capgo.App"), "https://capgo.app")
        XCTAssertEqual(YoutubePlayerReferer.pageOrigin(configured: "http://localhost:3000/app"), "http://localhost:3000")
    }

    func testPageOriginFallsBackToDefault() {
        XCTAssertEqual(YoutubePlayerReferer.pageOrigin(configured: nil), "https://localhost")
        XCTAssertEqual(YoutubePlayerReferer.pageOrigin(configured: "not a url"), "https://localhost")
        XCTAssertEqual(YoutubePlayerReferer.pageOrigin(configured: "capacitor://localhost"), "https://localhost")
    }

    func testBaseURLIsHttpsOriginWithTrailingSlash() {
        XCTAssertEqual(YoutubePlayerReferer.baseURL(forOrigin: "https://localhost").absoluteString, "https://localhost/")
        XCTAssertEqual(YoutubePlayerReferer.baseURL(forOrigin: "http://localhost:3000").absoluteString, "http://localhost:3000/")
        XCTAssertEqual(YoutubePlayerReferer.baseURL(forOrigin: "https://localhost").host, "localhost")
    }

    // MARK: - Player HTML Tests

    private func playerHTML(origin: String = "https://localhost", videoId: String = "M7lc1UVf-VE") -> String {
        YoutubePlayerHTML.document(
            videoId: videoId,
            playerId: "yt-player",
            playerVarsJSON: "{\"origin\":\"\(origin)\"}",
            origin: origin,
            eventHandlerName: YoutubePlayerPlugin.eventHandlerName
        )
    }

    func testPlayerHTMLLoadsIFrameAPIOverHttps() {
        let html = playerHTML()
        XCTAssertEqual(YoutubePlayerHTML.iframeAPIURL, "https://www.youtube.com/iframe_api")
        XCTAssertTrue(html.contains("<script src=\"https://www.youtube.com/iframe_api\"></script>"))
    }

    func testPlayerHTMLDoesNotUseCustomSchemeOrHostOverride() {
        let html = playerHTML()
        XCTAssertFalse(html.contains("capgo-youtube"))
        XCTAssertFalse(html.contains("<base "))
        XCTAssertFalse(html.contains("host:"))
    }

    func testPlayerHTMLEmbedsIdsAndOrigin() {
        let html = playerHTML(origin: "https://capgo.app", videoId: "abc123")
        XCTAssertTrue(html.contains("videoId: 'abc123'"))
        XCTAssertTrue(html.contains("var playerId = 'yt-player';"))
        XCTAssertTrue(html.contains("vars.origin = 'https://capgo.app';"))
        XCTAssertTrue(html.contains("window.webkit.messageHandlers.\(YoutubePlayerPlugin.eventHandlerName)"))
    }

    func testPlayerHTMLEscapesVideoId() {
        let html = playerHTML(videoId: "a'b\\c\"d")
        XCTAssertTrue(html.contains("videoId: 'a\\'b\\\\c\\\"d'"))
    }

    func testPlayerHTMLEscapesClosingScriptTag() {
        let payload = "x</script><script>alert(1)</script><!--"
        let html = YoutubePlayerHTML.document(
            videoId: payload,
            playerId: payload,
            playerVarsJSON: "{\"playlist\":\"\(payload)\"}",
            origin: "https://localhost",
            eventHandlerName: YoutubePlayerPlugin.eventHandlerName
        )
        let safeHTML = playerHTML()
        for token in ["</script>", "<script"] {
            XCTAssertEqual(html.components(separatedBy: token).count, safeHTML.components(separatedBy: token).count)
        }
        XCTAssertFalse(html.contains("<!--"))
        XCTAssertTrue(html.contains("videoId: 'x\\u003C/script\\u003E"))
    }

    func testPlayerHTMLRetainsPauseRequestedBeforeReady() {
        let html = playerHTML()
        XCTAssertTrue(html.contains("function requestPause()"))
        XCTAssertTrue(html.contains("window.pauseRequested = true;"))
        XCTAssertTrue(html.contains("vars.autoplay = 0;"))
    }

    func testEscapeJavaScriptEscapesControlCharacters() {
        XCTAssertEqual(YoutubePlayerHTML.escapeJavaScript("a'b\nc"), "a\\'b\\nc")
        XCTAssertEqual(YoutubePlayerHTML.escapeJavaScript("\\"), "\\\\")
    }

    // MARK: - Frame Validation Tests

    func testFrameValidationAcceptsMinimumSize() throws {
        let frame = try YoutubePlayerFrame(x: 0, y: 0, width: 200, height: 200)
        XCTAssertEqual(frame.width, 200)
        XCTAssertEqual(frame.height, 200)
    }

    func testFrameValidationRejectsUndersizedFrame() {
        XCTAssertThrowsError(try YoutubePlayerFrame(x: 0, y: 0, width: 199, height: 200)) { error in
            XCTAssertEqual(error as? YoutubePlayerFrameError, .invalidDimensions)
        }
    }

    func testFrameFromJSObjectUsesPlayerFrame() throws {
        let frame = try YoutubePlayerFrame.from(
            playerFrame: ["x": 10, "y": 20, "width": 320, "height": 240],
            playerSize: nil
        )
        XCTAssertEqual(frame.x, 10)
        XCTAssertEqual(frame.y, 20)
        XCTAssertEqual(frame.width, 320)
        XCTAssertEqual(frame.height, 240)
    }

    func testPluginHasCreatePlayerMethod() {
        let methodNames = plugin.pluginMethods.map { $0.name }
        XCTAssertTrue(methodNames.contains("createPlayer"))
        XCTAssertTrue(methodNames.contains("setPlayerFrame"))
    }

    // MARK: - Echo Tests

    func testEcho() {
        let value = "Hello, World!"
        let result = implementation.echo(value)
        XCTAssertEqual(value, result, "Echo should return the same value")
    }

    func testEchoEmptyString() {
        let value = ""
        let result = implementation.echo(value)
        XCTAssertEqual(value, result, "Echo should handle empty strings")
    }

    func testEchoSpecialCharacters() {
        let specialChars = "!@#$%^&*()_+-=[]{}|;':\",./<>?"
        let result = implementation.echo(specialChars)
        XCTAssertEqual(specialChars, result, "Echo should handle special characters")
    }

    func testEchoUnicode() {
        let unicodeString = "Hello 世界 🌍"
        let result = implementation.echo(unicodeString)
        XCTAssertEqual(unicodeString, result, "Echo should handle Unicode characters")
    }

    func testEchoLongString() {
        let longString = String(repeating: "a", count: 10000)
        let result = implementation.echo(longString)
        XCTAssertEqual(longString, result, "Echo should handle long strings")
    }

    func testEchoMultipleCalls() {
        let values = ["first", "second", "third"]
        for value in values {
            let result = implementation.echo(value)
            XCTAssertEqual(value, result, "Echo should work correctly on multiple calls")
        }
    }

    // MARK: - Plugin Tests

    func testPluginIdentifier() {
        XCTAssertEqual(plugin.identifier, "YoutubePlayerPlugin", "Plugin identifier should be correct")
    }

    func testPluginJsName() {
        XCTAssertEqual(plugin.jsName, "YoutubePlayer", "Plugin JS name should be correct")
    }

    func testPluginMethods() {
        let methodNames = plugin.pluginMethods.map { $0.name }
        XCTAssertTrue(methodNames.contains("getPluginVersion"), "Plugin should have getPluginVersion method")
    }

    func testPluginMethodCount() {
        // Plugin should have multiple methods including initialize, playVideo, pauseVideo, etc.
        XCTAssertGreaterThanOrEqual(plugin.pluginMethods.count, 30, "Plugin should have at least 30 methods")
    }

    // MARK: - Implementation Tests

    func testImplementationExists() {
        XCTAssertNotNil(implementation, "Implementation should be initialized")
    }

    // MARK: - String Validation Tests

    func testEmptyStringHandling() {
        let emptyString = ""
        let result = implementation.echo(emptyString)
        XCTAssertNotNil(result, "Echo should not return nil for empty string")
        XCTAssertEqual(result.count, 0, "Echo should return empty string")
    }

    func testWhitespaceHandling() {
        let whitespace = "   \n\t   "
        let result = implementation.echo(whitespace)
        XCTAssertEqual(whitespace, result, "Echo should preserve whitespace")
    }

    func testNewlineHandling() {
        let multiline = "Line 1\nLine 2\nLine 3"
        let result = implementation.echo(multiline)
        XCTAssertEqual(multiline, result, "Echo should handle newlines")
    }

    // MARK: - Memory and Performance Tests

    func testMemoryAllocation() {
        for _ in 0..<100 {
            let tempImpl = YoutubePlayer()
            _ = tempImpl.echo("test")
            XCTAssertNotNil(tempImpl)
        }
    }

    func testPerformanceEcho() {
        let testString = "Performance test string"
        self.measure {
            for _ in 0..<1000 {
                _ = implementation.echo(testString)
            }
        }
    }

    func testPerformanceLargeString() {
        let largeString = String(repeating: "x", count: 100000)
        self.measure {
            _ = implementation.echo(largeString)
        }
    }

    // MARK: - Thread Safety Tests

    func testConcurrentEchoCalls() {
        let expectation = XCTestExpectation(description: "Concurrent echo calls")
        let iterations = 100
        var completedCount = 0

        for i in 0..<iterations {
            DispatchQueue.global().async {
                let result = self.implementation.echo("Test \(i)")
                XCTAssertEqual(result, "Test \(i)")

                DispatchQueue.main.async {
                    completedCount += 1
                    if completedCount == iterations {
                        expectation.fulfill()
                    }
                }
            }
        }

        wait(for: [expectation], timeout: 5.0)
    }

    // MARK: - Type Tests

    func testImplementationType() {
        XCTAssertTrue(implementation is YoutubePlayer, "Implementation should be of type YoutubePlayer")
        XCTAssertTrue(implementation is NSObject, "YoutubePlayer should inherit from NSObject")
    }

    func testPluginType() {
        XCTAssertTrue(plugin is YoutubePlayerPlugin, "Plugin should be of type YoutubePlayerPlugin")
    }

    // MARK: - Input Validation Tests

    func testEchoWithEmojiSequences() {
        let emojiString = "👨‍👩‍👧‍👦🏳️‍🌈"
        let result = implementation.echo(emojiString)
        XCTAssertEqual(emojiString, result, "Echo should handle complex emoji sequences")
    }

    func testEchoWithControlCharacters() {
        let controlChars = "\u{0001}\u{0002}\u{0003}"
        let result = implementation.echo(controlChars)
        XCTAssertEqual(controlChars, result, "Echo should handle control characters")
    }

    func testEchoWithNullCharacter() {
        let nullChar = "Test\u{0000}String"
        let result = implementation.echo(nullChar)
        XCTAssertEqual(nullChar, result, "Echo should handle null characters")
    }

    // MARK: - Edge Cases

    func testEchoSingleCharacter() {
        let single = "a"
        let result = implementation.echo(single)
        XCTAssertEqual(single, result, "Echo should handle single character")
    }

    func testEchoNumericString() {
        let numeric = "1234567890"
        let result = implementation.echo(numeric)
        XCTAssertEqual(numeric, result, "Echo should handle numeric strings")
    }

    func testEchoMixedContent() {
        let mixed = "Hello123!@# 世界🌍\nNew Line"
        let result = implementation.echo(mixed)
        XCTAssertEqual(mixed, result, "Echo should handle mixed content")
    }

    #if canImport(CapgoNativeSurfaceCore) || canImport(CapgoCapacitorNativeSurface)
    func testYoutubePlayerViewProviderVarsDefaults() {
        let vars = YoutubePlayerViewProvider.buildPlayerVars(
            options: ["videoId": "M7lc1UVf-VE"],
            videoId: "M7lc1UVf-VE",
            origin: "https://localhost"
        )
        XCTAssertEqual(YoutubePlayerViewProvider.providerViewType, "youtube-player")
        XCTAssertEqual(vars["playsinline"] as? Int, 1)
        XCTAssertEqual(vars["enablejsapi"] as? Int, 1)
        XCTAssertEqual(vars["controls"] as? Int, 1)
        XCTAssertEqual(vars["autoplay"] as? Int, 0)
        XCTAssertEqual(vars["origin"] as? String, "https://localhost")
        XCTAssertNil(vars["loop"])
        XCTAssertNil(vars["mute"])
        XCTAssertNil(vars["start"])
    }

    func testYoutubePlayerViewProviderVarsCustomOptions() {
        let vars = YoutubePlayerViewProvider.buildPlayerVars(
            options: [
                "videoId": "M7lc1UVf-VE",
                "autoplay": "1",
                "controls": "false",
                "loop": "true",
                "mute": "1",
                "startSeconds": "42.7"
            ],
            videoId: "M7lc1UVf-VE",
            origin: "https://capgo.app"
        )
        XCTAssertEqual(vars["autoplay"] as? Int, 1)
        XCTAssertEqual(vars["controls"] as? Int, 0)
        XCTAssertEqual(vars["loop"] as? Int, 1)
        XCTAssertEqual(vars["playlist"] as? String, "M7lc1UVf-VE")
        XCTAssertEqual(vars["mute"] as? Int, 1)
        XCTAssertEqual(vars["start"] as? Int, 42)
        XCTAssertEqual(vars["origin"] as? String, "https://capgo.app")
    }

    func testYoutubePlayerViewProviderIgnoresUnrepresentableStartSeconds() {
        for value in ["1e20", "1e308", "9223372036854775808", "-1", "nan", "inf"] {
            let vars = YoutubePlayerViewProvider.buildPlayerVars(
                options: ["startSeconds": value],
                videoId: "M7lc1UVf-VE",
                origin: "https://localhost"
            )
            XCTAssertNil(vars["start"], value)
        }
    }

    func testPluginLoadRegistersNativeSurfaceViewProvider() {
        plugin.load()
        let registered = NativeSurfaceRegistry.shared.viewProvider(type: YoutubePlayerViewProvider.providerViewType)
        XCTAssertNotNil(registered)
        XCTAssertEqual(registered?.viewType, "youtube-player")
    }

    @MainActor
    func testPluginDeinitDestroysTrackedSurfacePlayers() async throws {
        plugin.load()
        let provider = try XCTUnwrap(
            NativeSurfaceRegistry.shared.viewProvider(type: YoutubePlayerViewProvider.providerViewType)
                as? YoutubePlayerViewProvider
        )
        let container = UIView()
        for surfaceId in ["feed-1", "feed-2"] {
            container.addSubview(provider.createView(surfaceId: surfaceId, options: [:]))
        }
        XCTAssertEqual(provider.webViewsBySurfaceId.count, 2)

        weak var releasedPlugin = plugin
        plugin = nil
        for _ in 0..<100 where !provider.webViewsBySurfaceId.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertNil(releasedPlugin)
        XCTAssertTrue(provider.webViewsBySurfaceId.isEmpty)
        XCTAssertTrue(container.subviews.isEmpty)
    }
    #endif
}
