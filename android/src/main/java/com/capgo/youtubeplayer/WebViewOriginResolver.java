package com.capgo.youtubeplayer;

import android.app.Activity;
import android.os.Looper;
import android.webkit.WebView;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import com.getcapacitor.JSObject;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.Supplier;

/** Resolves the Capacitor WebView URL for YouTube IFrame origin. WebView.getUrl() requires the main thread. */
public final class WebViewOriginResolver {

    static final String DEFAULT_ORIGIN = "https://localhost";
    private static final long UI_THREAD_TIMEOUT_MS = 5_000L;

    private WebViewOriginResolver() {}

    public static String normalizeOrigin(@Nullable String url) {
        if (url == null || url.isEmpty()) {
            return DEFAULT_ORIGIN;
        }
        return url;
    }

    /**
     * Returns the IFrame origin for playerVars. An explicit string origin is kept unchanged and the WebView
     * is not read. Otherwise the WebView origin is read once and stored in playerVars.
     */
    public static String resolvePlayerOrigin(@NonNull JSObject playerVars, @NonNull Supplier<String> webViewOrigin) {
        if (playerVars.has("origin")) {
            String explicitOrigin = playerVars.getString("origin");
            if (explicitOrigin != null) {
                return explicitOrigin;
            }
        }
        String origin = webViewOrigin.get();
        playerVars.put("origin", origin);
        return origin;
    }

    public static String readOrigin(@Nullable WebView webView, @Nullable Activity activity) {
        if (webView == null || activity == null) {
            return DEFAULT_ORIGIN;
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            return normalizeOrigin(webView.getUrl());
        }
        AtomicReference<String> origin = new AtomicReference<>(DEFAULT_ORIGIN);
        CountDownLatch latch = new CountDownLatch(1);
        activity.runOnUiThread(() -> {
            try {
                origin.set(normalizeOrigin(webView.getUrl()));
            } finally {
                latch.countDown();
            }
        });
        try {
            if (!latch.await(UI_THREAD_TIMEOUT_MS, TimeUnit.MILLISECONDS)) {
                return DEFAULT_ORIGIN;
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        return origin.get();
    }
}
