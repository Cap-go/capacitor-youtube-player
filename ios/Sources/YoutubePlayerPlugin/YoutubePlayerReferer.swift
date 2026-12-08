import Foundation

/// Resolves the origin the native player document is loaded with.
///
/// YouTube embeds check the embedding origin: a `youtube.com` Referer is answered with error 152-4 and a missing
/// Referer with error 153. The player page therefore gets a real https base URL that is not youtube.com, and the
/// embed iframe sends that origin as its Referer.
enum YoutubePlayerReferer {
    static let defaultReferer = "https://localhost"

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

    /// `scheme://host[:port]` of the configured Referer, or of the default when the value is not a valid http(s) URL.
    static func pageOrigin(configured: String?) -> String {
        let value = isValidReferer(configured) ? configured! : defaultReferer
        guard
            let url = URL(string: value),
            let scheme = url.scheme?.lowercased(),
            let host = url.host?.lowercased()
        else {
            return defaultReferer
        }

        let hostPart = host.contains(":") ? "[\(host)]" : host
        if let port = url.port {
            return "\(scheme)://\(hostPart):\(port)"
        }
        return "\(scheme)://\(hostPart)"
    }

    static func baseURL(forOrigin origin: String) -> URL {
        URL(string: origin + "/") ?? URL(string: defaultReferer + "/")!
    }
}
