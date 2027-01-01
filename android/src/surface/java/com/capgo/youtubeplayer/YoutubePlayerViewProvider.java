package com.capgo.youtubeplayer;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Color;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import app.capgo.nativesurface.core.NativeViewProvider;
import com.getcapacitor.JSObject;
import java.net.URI;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.Supplier;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Mode B ({@link NativeViewProvider}) host for scroll-linked inline YouTube embeds.
 *
 * <p>Hosts a genuine Android {@link WebView} running the official YouTube IFrame Player API
 * inside a {@code @capgo/capacitor-native-surface} container so inline players stay compliant
 * with YouTube IFrame API Terms of Service.
 */
public final class YoutubePlayerViewProvider implements NativeViewProvider {

    public static final String VIEW_TYPE = "youtube-player";
    private static final String JS_BRIDGE_NAME = "CapgoYoutubePlayerBridge";
    private static final String REQUEST_PAUSE_SCRIPT = "if(window.requestPause){requestPause();}";

    @Nullable
    private volatile YoutubePlayerJsBridge.EventEmitter eventEmitter;

    @Nullable
    private volatile Supplier<String> originSupplier;

    final ConcurrentHashMap<String, WebView> webViews = new ConcurrentHashMap<>();
    /** Surfaces asked to pause; replayed on {@code playerReady} in case the page had not loaded its script yet. */
    final Set<String> pendingPauses = ConcurrentHashMap.newKeySet();

    public YoutubePlayerViewProvider(@Nullable YoutubePlayerJsBridge.EventEmitter eventEmitter, @NonNull Supplier<String> originSupplier) {
        this.eventEmitter = eventEmitter;
        this.originSupplier = originSupplier;
    }

    @NonNull
    @Override
    public String getViewType() {
        return VIEW_TYPE;
    }

    @NonNull
    @Override
    @SuppressLint("SetJavaScriptEnabled")
    public View createView(@NonNull Context context, @NonNull String surfaceId, @NonNull Map<String, String> options) {
        WebView existing = webViews.get(surfaceId);
        if (existing != null) {
            destroyView(surfaceId, existing);
        }

        WebView webView = new WebView(context);
        webView.setBackgroundColor(Color.BLACK);
        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setMediaPlaybackRequiresUserGesture(false);
        settings.setDomStorageEnabled(true);
        webView.setWebChromeClient(new WebChromeClient());

        webView.addJavascriptInterface(
            new YoutubePlayerJsBridge((type, data) -> onPlayerEvent(surfaceId, type, data), surfaceId),
            JS_BRIDGE_NAME
        );

        webViews.put(surfaceId, webView);

        String rawVideoId = options.get("videoId");
        String videoId = rawVideoId != null ? rawVideoId.trim() : "";
        if (!videoId.isEmpty()) {
            Supplier<String> supplier = originSupplier;
            String origin = resolveOrigin(options.get("origin"), supplier != null ? supplier.get() : null);
            String playerVarsJson = buildPlayerVarsJson(options, videoId, origin);
            String html = YoutubePlayerHtmlBuilder.build(videoId, surfaceId, playerVarsJson, origin);
            webView.loadDataWithBaseURL(resolveBaseUrl(origin), html, "text/html", "UTF-8", null);
        }

        return webView;
    }

    @Override
    public void destroyView(@NonNull String surfaceId, @NonNull View view) {
        WebView webView = webViews.remove(surfaceId);
        pendingPauses.remove(surfaceId);
        // An untracked view was already destroyed, e.g. by detach() before the surface host unmounts it.
        if (webView != null) {
            webView.stopLoading();
            webView.loadUrl("about:blank");
            webView.removeJavascriptInterface(JS_BRIDGE_NAME);
            webView.onPause();
            if (webView.getParent() instanceof ViewGroup) {
                ((ViewGroup) webView.getParent()).removeView(webView);
            }
            webView.removeAllViews();
            webView.destroy();
        }
    }

    /** Destroys every tracked player and drops the plugin callbacks. The registry may keep this provider afterwards. */
    void detach() {
        eventEmitter = null;
        originSupplier = null;
        for (Map.Entry<String, WebView> entry : webViews.entrySet()) {
            destroyView(entry.getKey(), entry.getValue());
        }
    }

    void pauseAll() {
        for (String surfaceId : webViews.keySet()) {
            pendingPauses.add(surfaceId);
            requestPause(surfaceId);
        }
    }

    void onPlayerEvent(@NonNull String surfaceId, @NonNull String type, @NonNull JSObject data) {
        if ("playerReady".equals(type) && pendingPauses.remove(surfaceId)) {
            requestPause(surfaceId);
        }
        YoutubePlayerJsBridge.EventEmitter emitter = eventEmitter;
        if (emitter != null) {
            emitter.emitPlayerEvent(type, data);
        }
    }

    private void requestPause(@NonNull String surfaceId) {
        WebView webView = webViews.get(surfaceId);
        if (webView != null) {
            webView.post(() -> webView.evaluateJavascript(REQUEST_PAUSE_SCRIPT, null));
        }
    }

    static String buildPlayerVarsJson(@NonNull Map<String, String> options, @NonNull String videoId, @NonNull String origin) {
        JSONObject playerVars = new JSONObject();
        try {
            playerVars.put("playsinline", 1);
            playerVars.put("enablejsapi", 1);
            playerVars.put("controls", isFalsy(options.get("controls")) ? 0 : 1);
            playerVars.put("autoplay", isTruthy(options.get("autoplay")) ? 1 : 0);
            playerVars.put("showinfo", 0);
            playerVars.put("rel", 0);
            playerVars.put("modestbranding", 1);
            playerVars.put("origin", origin);

            if (isTruthy(options.get("loop"))) {
                playerVars.put("loop", 1);
                if (!videoId.isEmpty()) {
                    playerVars.put("playlist", videoId);
                }
            }

            if (isTruthy(options.get("mute"))) {
                playerVars.put("mute", 1);
            }

            String rawStart = options.get("startSeconds");
            if (rawStart != null) {
                String trimmed = rawStart.trim();
                if (!trimmed.isEmpty()) {
                    try {
                        double parsed = Double.parseDouble(trimmed);
                        if (Double.isFinite(parsed) && parsed >= 0) {
                            playerVars.put("start", (int) Math.floor(parsed));
                        }
                    } catch (NumberFormatException ignored) {
                        // Ignore non-numeric startSeconds values.
                    }
                }
            }
        } catch (JSONException ignored) {
            // Standard primitive/string keys never fail JSON serialization.
        }
        return playerVars.toString();
    }

    static String resolveOrigin(@Nullable String explicitOrigin, @Nullable String fallbackOrigin) {
        if (isValidHttpOrigin(explicitOrigin)) {
            return normalizeHttpOrigin(explicitOrigin);
        }
        if (isValidHttpOrigin(fallbackOrigin)) {
            return normalizeHttpOrigin(fallbackOrigin);
        }
        return WebViewOriginResolver.DEFAULT_ORIGIN;
    }

    static String resolveBaseUrl(@Nullable String origin) {
        String resolved = resolveOrigin(origin, WebViewOriginResolver.DEFAULT_ORIGIN);
        return resolved.endsWith("/") ? resolved : resolved + "/";
    }

    private static boolean isValidHttpOrigin(@Nullable String value) {
        if (value == null || value.trim().isEmpty()) {
            return false;
        }
        try {
            URI uri = URI.create(value.trim());
            String scheme = uri.getScheme();
            String host = uri.getHost();
            return (
                scheme != null && ("http".equalsIgnoreCase(scheme) || "https".equalsIgnoreCase(scheme)) && host != null && !host.isEmpty()
            );
        } catch (IllegalArgumentException error) {
            return false;
        }
    }

    private static String normalizeHttpOrigin(@NonNull String value) {
        URI uri = URI.create(value.trim());
        String scheme = uri.getScheme().toLowerCase(Locale.ROOT);
        String host = uri.getHost().toLowerCase(Locale.ROOT);
        int port = uri.getPort();
        if (port >= 0) {
            return scheme + "://" + host + ":" + port;
        }
        return scheme + "://" + host;
    }

    private static boolean isTruthy(@Nullable String value) {
        if (value == null) {
            return false;
        }
        String normalized = value.trim().toLowerCase(Locale.ROOT);
        return "1".equals(normalized) || "true".equals(normalized);
    }

    private static boolean isFalsy(@Nullable String value) {
        if (value == null) {
            return false;
        }
        String normalized = value.trim().toLowerCase(Locale.ROOT);
        return "0".equals(normalized) || "false".equals(normalized);
    }
}
