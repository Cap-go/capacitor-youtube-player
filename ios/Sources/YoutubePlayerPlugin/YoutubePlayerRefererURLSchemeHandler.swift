import Foundation
import WebKit

final class YoutubePlayerRefererURLSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "capgo-youtube"
    // YouTube rejects a youtube.com Referer (error 152-4) and a missing Referer (error 153): use a non-YouTube origin.
    static let defaultReferer = "https://localhost"

    private let referer: String
    private let playerHTML: String
    private var activeTasks: [ObjectIdentifier: URLSessionDataTask] = [:]
    private var pendingTasks = Set<ObjectIdentifier>()
    private let lock = NSLock()

    init(referer: String, playerHTML: String) {
        self.referer = referer
        self.playerHTML = playerHTML
        super.init()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(Self.missingURLError())
            return
        }

        if Self.isPlayerPage(requestURL) {
            servePlayerHTML(to: urlSchemeTask, requestURL: requestURL)
            return
        }

        guard Self.isProxiedHost(requestURL.host) else {
            urlSchemeTask.didFailWithError(Self.unsupportedHostError(requestURL))
            return
        }

        guard let httpsURL = Self.httpsURL(from: requestURL) else {
            urlSchemeTask.didFailWithError(Self.invalidProxyURLError(requestURL))
            return
        }

        let request = Self.proxyRequest(from: urlSchemeTask.request, to: httpsURL, referer: referer)

        let taskID = ObjectIdentifier(urlSchemeTask)
        lock.lock()
        pendingTasks.insert(taskID)
        lock.unlock()

        // Cookies supplied through the `cookies` option live in the WKWebView cookie store, not in HTTPCookieStorage.shared.
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self else { return }

            var proxiedRequest = request
            if proxiedRequest.value(forHTTPHeaderField: "Cookie") == nil {
                let matching = Self.cookies(cookies, matching: httpsURL)
                if !matching.isEmpty {
                    for (field, value) in HTTPCookie.requestHeaderFields(with: matching) {
                        proxiedRequest.setValue(value, forHTTPHeaderField: field)
                    }
                    proxiedRequest.httpShouldHandleCookies = false
                }
            }

            self.startProxyTask(proxiedRequest, for: urlSchemeTask)
        }
    }

    private func startProxyTask(_ request: URLRequest, for urlSchemeTask: WKURLSchemeTask) {
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }

                self.lock.lock()
                self.activeTasks.removeValue(forKey: ObjectIdentifier(urlSchemeTask))
                self.lock.unlock()

                if let error = error {
                    urlSchemeTask.didFailWithError(error)
                    return
                }

                guard let response = response else {
                    urlSchemeTask.didFailWithError(Self.emptyResponseError())
                    return
                }

                urlSchemeTask.didReceive(response)

                if let data = data {
                    urlSchemeTask.didReceive(data)
                }

                urlSchemeTask.didFinish()
            }
        }

        // Register the task and consume the pending marker together so a concurrent stop cannot miss it.
        lock.lock()
        guard pendingTasks.remove(ObjectIdentifier(urlSchemeTask)) != nil else {
            lock.unlock()
            return
        }
        activeTasks[ObjectIdentifier(urlSchemeTask)] = task
        lock.unlock()
        task.resume()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        lock.lock()
        pendingTasks.remove(ObjectIdentifier(urlSchemeTask))
        let task = activeTasks.removeValue(forKey: ObjectIdentifier(urlSchemeTask))
        lock.unlock()
        task?.cancel()
    }

    /// Headers that must not be forwarded: the proxy sets Referer and Cookie itself, and the custom scheme Origin
    /// (`capgo-youtube://...`) is not a valid web origin for YouTube.
    private static let droppedHeaderFields: Set<String> = ["referer", "cookie", "origin", "host", "content-length"]

    /// Builds the HTTPS request for a proxied scheme task, keeping its method, body and headers
    /// (the embed player sends `/youtubei/v1/...` calls as POST with a JSON body).
    static func proxyRequest(from incoming: URLRequest, to httpsURL: URL, referer: String) -> URLRequest {
        var request = URLRequest(url: httpsURL)
        request.httpMethod = incoming.httpMethod ?? "GET"
        for (field, value) in incoming.allHTTPHeaderFields ?? [:] where !droppedHeaderFields.contains(field.lowercased()) {
            request.setValue(value, forHTTPHeaderField: field)
        }
        if let body = incoming.httpBody {
            request.httpBody = body
        } else if let stream = incoming.httpBodyStream {
            request.httpBody = readAll(stream)
        }
        request.setValue(referer, forHTTPHeaderField: "Referer")
        return request
    }

    private static func readAll(_ stream: InputStream) -> Data {
        var data = Data()
        let bufferSize = 16 * 1024
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        stream.open()
        defer { stream.close() }
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: bufferSize)
            if read <= 0 {
                break
            }
            data.append(buffer, count: read)
        }
        return data
    }

    static func cookies(_ cookies: [HTTPCookie], matching url: URL) -> [HTTPCookie] {
        guard let host = url.host?.lowercased() else {
            return []
        }
        let path = url.path.isEmpty ? "/" : url.path

        return cookies.filter { cookie in
            let rawDomain = cookie.domain.lowercased()
            let domain = String(rawDomain.drop(while: { $0 == "." }))
            // A leading dot means the cookie applies to subdomains; otherwise it is host-only.
            let domainMatches = rawDomain.hasPrefix(".")
                ? (host == domain || host.hasSuffix(".\(domain)"))
                : host == domain
            guard domainMatches else {
                return false
            }
            if cookie.isSecure && url.scheme != "https" {
                return false
            }
            let cookiePath = cookie.path.isEmpty ? "/" : cookie.path
            if path == cookiePath {
                return true
            }
            guard path.hasPrefix(cookiePath) else {
                return false
            }
            return cookiePath.hasSuffix("/") || path[path.index(path.startIndex, offsetBy: cookiePath.count)] == "/"
        }
    }

    static func playerPageURL() -> URL {
        URL(string: "\(scheme)://www.youtube.com/player")!
    }

    static func httpsURL(from url: URL) -> URL? {
        guard url.scheme == scheme else {
            return nil
        }

        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        components.scheme = "https"
        if components.port == 443 {
            components.port = nil
        }
        if components.path.isEmpty {
            components.path = "/"
        }
        return components.url
    }

    static func isProxiedHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else {
            return false
        }

        let exactHosts = [
            "youtube.com",
            "youtube-nocookie.com",
            "youtu.be",
            "googlevideo.com",
            "ytimg.com",
            "gstatic.com"
        ]

        for exactHost in exactHosts where host == exactHost || host.hasSuffix(".\(exactHost)") {
            return true
        }

        return false
    }

    static func isValidReferer(_ referer: String?) -> Bool {
        guard
            let referer,
            let url = URL(string: referer),
            let host = url.host,
            !host.isEmpty,
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else {
            return false
        }

        return true
    }

    private static func isPlayerPage(_ url: URL) -> Bool {
        guard url.scheme == scheme, url.host == "www.youtube.com" else {
            return false
        }

        let path = url.path
        return path == "/player" || path == "/player/"
    }

    private func servePlayerHTML(to urlSchemeTask: WKURLSchemeTask, requestURL: URL) {
        let data = Data(playerHTML.utf8)
        let headers = ["Content-Type": "text/html; charset=utf-8"]
        let response = HTTPURLResponse(
            url: requestURL,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )

        guard let response else {
            urlSchemeTask.didFailWithError(Self.emptyResponseError())
            return
        }

        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    private static func missingURLError() -> NSError {
        NSError(domain: "YoutubePlayer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing request URL"])
    }

    private static func unsupportedHostError(_ url: URL) -> NSError {
        NSError(
            domain: "YoutubePlayer",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: "Host is not proxied for YouTube playback: \(url.host ?? "unknown")"]
        )
    }

    private static func invalidProxyURLError(_ url: URL) -> NSError {
        NSError(
            domain: "YoutubePlayer",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Unable to proxy URL: \(url.absoluteString)"]
        )
    }

    private static func emptyResponseError() -> NSError {
        NSError(domain: "YoutubePlayer", code: 3, userInfo: [NSLocalizedDescriptionKey: "Empty response from proxied request"])
    }
}
