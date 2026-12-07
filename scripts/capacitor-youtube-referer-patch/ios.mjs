import path from 'node:path';

import {
  BROKEN_IOS_REQUEST_URL_CALL,
  BROKEN_IOS_URL_REQUEST_HELPER,
  DEFAULT_REFERER,
  FIXED_IOS_REQUEST_URL_CALL,
  FIXED_IOS_URL_REQUEST_HELPER,
  PATCH_HOST_REVISION,
  PATCH_MARKER,
  PatchAnchorError,
  fileExists,
  migrateDefaultReferer,
  readText,
  isRefererPatchContentCurrent,
  replaceOnce,
} from './shared.mjs';

export const IOS_HTTP_REQUEST_HANDLER = path.join(
  'node_modules',
  '@capacitor',
  'ios',
  'Sources',
  'Capacitor',
  'Plugins',
  'HttpRequestHandler.swift',
);
export const IOS_WEBVIEW_ASSET_HANDLER = path.join(
  'node_modules',
  '@capacitor',
  'ios',
  'Sources',
  'Capacitor',
  'WebViewAssetHandler.swift',
);
export const IOS_BRIDGE_VIEW_CONTROLLER = path.join(
  'node_modules',
  '@capacitor',
  'ios',
  'Sources',
  'Capacitor',
  'CAPBridgeViewController.swift',
);

export const IOS_URL_REQUEST = path.join(
  'node_modules',
  '@capacitor',
  'ios',
  'Sources',
  'Capacitor',
  'Plugins',
  'CapacitorUrlRequest.swift',
);

/**
 * The HttpRequestHandler patch reads the URL through `request.request.url`, where `request` is a
 * `CapacitorUrlRequest` that wraps a `URLRequest`. Refuse to patch Capacitor builds that changed this shape.
 * @param {string} rootDir
 */
export function assertIosPatchPreconditions(rootDir) {
  const file = path.join(rootDir, IOS_URL_REQUEST);
  if (!fileExists(file)) {
    throw new PatchAnchorError(`Unable to find ${IOS_URL_REQUEST} in ${rootDir}`);
  }
  if (!/public var request:\s*URLRequest\b/.test(readText(file))) {
    throw new PatchAnchorError(
      `Unable to apply patch: CapacitorUrlRequest no longer exposes \`request: URLRequest\` (${IOS_URL_REQUEST})`,
    );
  }
}

export const IOS_PATCH_TARGETS = [
  [IOS_HTTP_REQUEST_HANDLER, patchIosHttpRequestHandler],
  [IOS_WEBVIEW_ASSET_HANDLER, patchIosWebViewAssetHandler],
  [IOS_BRIDGE_VIEW_CONTROLLER, patchIosBridgeViewController],
];

/**
 * Patch Capacitor's iOS native HTTP request handler.
 * @param {string} content
 * @returns {string}
 */
const LEGACY_IOS_IS_YOUTUBE_HOST = `private func isYoutubeHost(_ url: URL?) -> Bool {
    guard let host = url?.host?.lowercased() else {
        return false
    }

    return host == "youtube.com" ||
        host.hasSuffix(".youtube.com") ||
        host == "youtube-nocookie.com" ||
        host.hasSuffix(".youtube-nocookie.com") ||
        host == "youtu.be" ||
        host.hasSuffix(".youtu.be")
}`;

const CURRENT_IOS_IS_YOUTUBE_HOST = `private func isYoutubeHost(_ url: URL?) -> Bool {
    guard let host = url?.host?.lowercased() else {
        return false
    }

    return host == "youtube.com" ||
        host.hasSuffix(".youtube.com") ||
        host == "youtube-nocookie.com" ||
        host.hasSuffix(".youtube-nocookie.com") ||
        host == "youtu.be" ||
        host.hasSuffix(".youtu.be") ||
        host == "googlevideo.com" ||
        host.hasSuffix(".googlevideo.com") ||
        host == "ytimg.com" ||
        host.hasSuffix(".ytimg.com") ||
        host == "gstatic.com" ||
        host.hasSuffix(".gstatic.com")
}`;

function upgradeIosHttpRequestHandlerHostList(content) {
  if (content.includes(CURRENT_IOS_IS_YOUTUBE_HOST) || content.includes(PATCH_HOST_REVISION)) {
    return content;
  }

  return replaceOnce(content, LEGACY_IOS_IS_YOUTUBE_HOST, CURRENT_IOS_IS_YOUTUBE_HOST, 'iOS HttpRequestHandler host list upgrade');
}

function repairIosRequestHelpers(content) {
  content = migrateDefaultReferer(content);
  if (content.includes(BROKEN_IOS_REQUEST_URL_CALL)) {
    content = replaceOnce(
      content,
      BROKEN_IOS_REQUEST_URL_CALL,
      FIXED_IOS_REQUEST_URL_CALL,
      'iOS HttpRequestHandler request URL repair',
    );
  }
  if (content.includes(BROKEN_IOS_URL_REQUEST_HELPER)) {
    content = replaceOnce(
      content,
      BROKEN_IOS_URL_REQUEST_HELPER,
      FIXED_IOS_URL_REQUEST_HELPER,
      'iOS HttpRequestHandler URLRequest helper visibility repair',
    );
  }
  return content;
}

function patchIosHttpRequestHandler(content) {
  if (isRefererPatchContentCurrent(content, IOS_HTTP_REQUEST_HANDLER)) {
    return content;
  }

  if (content.includes(PATCH_MARKER)) {
    return upgradeIosHttpRequestHandlerHostList(repairIosRequestHelpers(content));
  }

  const helperAnchor = `private func lowerCaseHeaderDictionary(_ headers: [AnyHashable: Any]) -> [String: Any] {
    // Lowercases the key of the headers dictionary.
    return Dictionary(uniqueKeysWithValues: headers.map({ (key: AnyHashable, value: Any) in
        return (String(describing: key).lowercased(), value)
    }))
}
`;

  const helperBlock = `${helperAnchor}
private func hasHeader(_ headers: [String: Any], named name: String) -> Bool {
    headers.keys.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
}

${CURRENT_IOS_IS_YOUTUBE_HOST}

private func isValidYoutubeReferer(_ referer: String?) -> Bool {
    guard
        let referer,
        let url = URL(string: referer),
        url.host != nil,
        let scheme = url.scheme?.lowercased(),
        scheme == "http" || scheme == "https"
    else {
        return false
    }

    return true
}

private func youtubeRefererValue(_ config: InstanceConfiguration?) -> String? {
    let pluginConfig = config?.getPluginConfig("YoutubePlayer")
    guard pluginConfig?.getBoolean("patchRefererHeader", false) == true else {
        return nil
    }

    let referer = pluginConfig?.getString("refererHeader", "${DEFAULT_REFERER}")
    return isValidYoutubeReferer(referer) ? referer : nil
}

private func applyYoutubePlayerDefaultRequestHeaders(_ headers: inout [String: Any], _ requestURL: URL?, _ config: InstanceConfiguration?) {
    if let userAgentString = config?.overridenUserAgentString, !hasHeader(headers, named: "User-Agent") {
        headers["User-Agent"] = userAgentString
    }

    if
        isYoutubeHost(requestURL),
        !hasHeader(headers, named: "Referer"),
        let referer = youtubeRefererValue(config)
    {
        headers["Referer"] = referer
    }
}

${FIXED_IOS_URL_REQUEST_HELPER}
    if
        isYoutubeHost(request.url),
        request.value(forHTTPHeaderField: "Referer") == nil,
        let referer = youtubeRefererValue(config)
    {
        request.setValue(referer, forHTTPHeaderField: "Referer")
    }
}

// ${PATCH_MARKER}: optional YouTube Referer support for Capacitor native requests.
`;

  content = replaceOnce(content, helperAnchor, helperBlock, 'iOS HttpRequestHandler helper block');

  const requestHeadersBlock = `        if let userAgentString = config?.overridenUserAgentString, headers["User-Agent"] == nil, headers["user-agent"] == nil {
            headers["User-Agent"] = userAgentString
        }

        request.setRequestHeaders(headers)
`;

  const patchedRequestHeadersBlock = `        ${FIXED_IOS_REQUEST_URL_CALL}

        request.setRequestHeaders(headers)
`;

  return replaceOnce(content, requestHeadersBlock, patchedRequestHeadersBlock, 'iOS HttpRequestHandler request headers');
}

/**
 * Patch Capacitor's iOS WebView asset handler.
 * @param {string} content
 * @returns {string}
 */
function patchIosWebViewAssetHandler(content) {
  if (content.includes(PATCH_MARKER)) {
    return content;
  }

  content = replaceOnce(
    content,
    `open class WebViewAssetHandler: NSObject, WKURLSchemeHandler {
    private var router: Router
    private var serverUrl: URL?
`,
    `open class WebViewAssetHandler: NSObject, WKURLSchemeHandler {
    private var router: Router
    private var serverUrl: URL?
    private var requestConfiguration: InstanceConfiguration?
`,
    'iOS WebViewAssetHandler stored config',
  );

  content = replaceOnce(
    content,
    `    open func setServerUrl(_ serverUrl: URL?) {
        self.serverUrl = serverUrl
    }
`,
    `    open func setServerUrl(_ serverUrl: URL?) {
        self.serverUrl = serverUrl
    }

    open func setRequestConfiguration(_ config: InstanceConfiguration?) {
        self.requestConfiguration = config
    }

    // ${PATCH_MARKER}: stores the instance configuration for optional Referer injection.
`,
    'iOS WebViewAssetHandler setter',
  );

  content = replaceOnce(
    content,
    `        if let targetUrl = urlComponents?.queryItems?.first(where: { $0.name == CapacitorBridge.httpInterceptorUrlParam })?.value,
           !targetUrl.isEmpty {
            urlRequest.url = URL(string: targetUrl)
        }

        let urlSession = URLSession.shared
`,
    `        if let targetUrl = urlComponents?.queryItems?.first(where: { $0.name == CapacitorBridge.httpInterceptorUrlParam })?.value,
           !targetUrl.isEmpty {
            urlRequest.url = URL(string: targetUrl)
        }

        applyYoutubePlayerDefaultRequestHeaders(&urlRequest, requestConfiguration)

        let urlSession = URLSession.shared
`,
    'iOS WebViewAssetHandler request hook',
  );

  return content;
}

/**
 * Patch the bridge view controller so intercepted requests get access to config.
 * @param {string} content
 * @returns {string}
 */
function patchIosBridgeViewController(content) {
  if (content.includes(PATCH_MARKER)) {
    return content;
  }

  return replaceOnce(
    content,
    `        let assetHandler = WebViewAssetHandler(router: router())
        assetHandler.setAssetPath(configuration.appLocation.path)
        assetHandler.setServerUrl(configuration.serverURL)
`,
    `        let assetHandler = WebViewAssetHandler(router: router())
        assetHandler.setAssetPath(configuration.appLocation.path)
        assetHandler.setServerUrl(configuration.serverURL)
        assetHandler.setRequestConfiguration(configuration)
        // ${PATCH_MARKER}: enable optional YouTube Referer injection for intercepted requests.
`,
    'iOS CAPBridgeViewController asset handler config',
  );
}
