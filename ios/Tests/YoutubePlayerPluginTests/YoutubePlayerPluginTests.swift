import XCTest
@testable import YoutubePlayerPlugin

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


    // MARK: - Referer Proxy Tests

    func testHttpsURLConversion() {
        let proxyURL = URL(string: "capgo-youtube://www.youtube.com/iframe_api")!
        let httpsURL = YoutubePlayerRefererURLSchemeHandler.httpsURL(from: proxyURL)
        XCTAssertEqual(httpsURL?.absoluteString, "https://www.youtube.com/iframe_api")
    }

    func testHttpsURLConversionWithQuery() {
        let proxyURL = URL(string: "capgo-youtube://www.youtube.com/embed/test?autoplay=1")!
        let httpsURL = YoutubePlayerRefererURLSchemeHandler.httpsURL(from: proxyURL)
        XCTAssertEqual(httpsURL?.absoluteString, "https://www.youtube.com/embed/test?autoplay=1")
    }

    func testInvalidRefererFallsBackToValidation() {
        XCTAssertFalse(YoutubePlayerRefererURLSchemeHandler.isValidReferer("capacitor://localhost"))
        XCTAssertFalse(YoutubePlayerRefererURLSchemeHandler.isValidReferer(nil))
        XCTAssertTrue(YoutubePlayerRefererURLSchemeHandler.isValidReferer("https://www.youtube.com"))
    }

    func testDefaultRefererIsNotYoutube() {
        let host = URL(string: YoutubePlayerRefererURLSchemeHandler.defaultReferer)?.host ?? ""
        XCTAssertTrue(YoutubePlayerRefererURLSchemeHandler.isValidReferer(YoutubePlayerRefererURLSchemeHandler.defaultReferer))
        XCTAssertFalse(host.hasSuffix("youtube.com"))
    }

    func testCookieMatchingUsesDomainPathAndSecureFlag() {
        func cookie(_ name: String, domain: String, path: String = "/", secure: Bool = false) -> HTTPCookie {
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: name,
                .value: "1",
                .domain: domain,
                .path: path
            ]
            if secure {
                properties[.secure] = "TRUE"
            }
            return HTTPCookie(properties: properties)!
        }

        let cookies = [
            cookie("a", domain: ".youtube.com"),
            cookie("b", domain: "www.youtube.com", path: "/embed"),
            cookie("c", domain: "example.com"),
            cookie("d", domain: ".youtube.com", path: "/watch"),
            cookie("e", domain: "youtube.com"),
            cookie("f", domain: ".youtube.com", path: "/embed/ab"),
            cookie("g", domain: ".youtube.com", path: "/embed/")
        ]
        let url = URL(string: "https://www.youtube.com/embed/abc")!
        let names = YoutubePlayerRefererURLSchemeHandler.cookies(cookies, matching: url).map { $0.name }
        XCTAssertEqual(names.sorted(), ["a", "b", "g"])

        let ytCookies = YoutubePlayerRefererURLSchemeHandler.cookies(cookies, matching: URL(string: "https://youtube.com/embedder")!)
        XCTAssertEqual(ytCookies.map { $0.name }.sorted(), ["a", "e"])
    }

    func testPlayerPageURLUsesProxyScheme() {
        XCTAssertEqual(
            YoutubePlayerRefererURLSchemeHandler.playerPageURL().absoluteString,
            "capgo-youtube://www.youtube.com/player"
        )
    }

    func testProxiedHostIncludesGooglevideo() {
        XCTAssertTrue(YoutubePlayerRefererURLSchemeHandler.isProxiedHost("r4---sn-test.googlevideo.com"))
        XCTAssertFalse(YoutubePlayerRefererURLSchemeHandler.isProxiedHost("example.com"))
    }

    func testGooglevideoProxyUrlConversion() {
        let proxyURL = URL(string: "capgo-youtube://r4---sn-test.googlevideo.com/videoplayback?itag=18")!
        let httpsURL = YoutubePlayerRefererURLSchemeHandler.httpsURL(from: proxyURL)
        XCTAssertEqual(httpsURL?.host, "r4---sn-test.googlevideo.com")
        XCTAssertEqual(httpsURL?.scheme, "https")
    }

    func testProxyRequestKeepsPostMethodBodyAndHeaders() {
        var incoming = URLRequest(url: URL(string: "capgo-youtube://www.youtube.com/youtubei/v1/player?key=k")!)
        incoming.httpMethod = "POST"
        incoming.httpBody = Data("{\"videoId\":\"abc\"}".utf8)
        incoming.setValue("application/json", forHTTPHeaderField: "Content-Type")
        incoming.setValue("capgo-youtube://www.youtube.com", forHTTPHeaderField: "Origin")
        incoming.setValue("capgo-youtube://www.youtube.com/embed/abc", forHTTPHeaderField: "Referer")
        let httpsURL = URL(string: "https://www.youtube.com/youtubei/v1/player?key=k")!

        let request = YoutubePlayerRefererURLSchemeHandler.proxyRequest(from: incoming, to: httpsURL, referer: "https://localhost")

        XCTAssertEqual(request.url, httpsURL)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.httpBody, Data("{\"videoId\":\"abc\"}".utf8))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Referer"), "https://localhost")
        XCTAssertNil(request.value(forHTTPHeaderField: "Origin"))
    }

    func testProxyRequestReadsBodyStream() {
        var incoming = URLRequest(url: URL(string: "capgo-youtube://www.youtube.com/youtubei/v1/log_event")!)
        incoming.httpMethod = "POST"
        incoming.httpBodyStream = InputStream(data: Data("payload".utf8))

        let request = YoutubePlayerRefererURLSchemeHandler.proxyRequest(
            from: incoming,
            to: URL(string: "https://www.youtube.com/youtubei/v1/log_event")!,
            referer: "https://localhost"
        )

        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.httpBody, Data("payload".utf8))
    }

    func testProxyRequestDefaultsToGet() {
        let incoming = URLRequest(url: URL(string: "capgo-youtube://i.ytimg.com/vi/abc/hqdefault.jpg")!)
        let request = YoutubePlayerRefererURLSchemeHandler.proxyRequest(
            from: incoming,
            to: URL(string: "https://i.ytimg.com/vi/abc/hqdefault.jpg")!,
            referer: "https://localhost"
        )
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertNil(request.httpBody)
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
}
