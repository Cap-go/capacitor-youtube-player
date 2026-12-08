package com.capgo.youtubeplayer;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;
import static org.robolectric.Shadows.shadowOf;

import android.app.Activity;
import android.os.Looper;
import android.webkit.WebView;
import com.getcapacitor.JSObject;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.android.controller.ActivityController;
import org.robolectric.annotation.Config;

/**
 * Reproduction (issue #95, inline path): initialize without playerVars.origin calls webViewOrigin on
 * Capacitor's plugin thread, which used to invoke WebView.getUrl() off the UI thread and throw.
 */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 36)
public class WebViewOriginResolverTest {

    private static final String APP_URL = "https://capgo-issue-95.test/app/";

    @Test
    public void normalizeOrigin_usesLocalhostWhenUrlMissing() {
        assertEquals(WebViewOriginResolver.DEFAULT_ORIGIN, WebViewOriginResolver.normalizeOrigin(null));
        assertEquals(WebViewOriginResolver.DEFAULT_ORIGIN, WebViewOriginResolver.normalizeOrigin(""));
    }

    @Test
    public void normalizeOrigin_returnsWebViewUrl() {
        assertEquals("https://example.com/app/", WebViewOriginResolver.normalizeOrigin("https://example.com/app/"));
    }

    @Test
    public void resolvePlayerOrigin_keepsExplicitOriginWithoutReadingWebView() {
        JSObject playerVars = new JSObject();
        playerVars.put("origin", "https://explicit.example");
        AtomicInteger reads = new AtomicInteger();

        String origin = WebViewOriginResolver.resolvePlayerOrigin(playerVars, () -> {
            reads.incrementAndGet();
            return APP_URL;
        });

        assertEquals("https://explicit.example", origin);
        assertEquals("https://explicit.example", playerVars.getString("origin"));
        assertEquals(0, reads.get());
    }

    @Test
    public void resolvePlayerOrigin_readsWebViewOnceWhenOriginMissing() {
        JSObject playerVars = new JSObject();
        AtomicInteger reads = new AtomicInteger();

        String origin = WebViewOriginResolver.resolvePlayerOrigin(playerVars, () -> {
            reads.incrementAndGet();
            return APP_URL;
        });

        assertEquals(APP_URL, origin);
        assertEquals(APP_URL, playerVars.getString("origin"));
        assertEquals(1, reads.get());
    }

    @Test
    public void readOrigin_fromBackgroundThread_readsUrlOnMainThread() throws Exception {
        ActivityController<Activity> controller = Robolectric.buildActivity(Activity.class);
        Activity activity = controller.setup().get();
        AtomicBoolean readOffMainThread = new AtomicBoolean(false);
        AtomicInteger reads = new AtomicInteger();
        WebView webView = new WebView(activity) {
            @Override
            public String getUrl() {
                reads.incrementAndGet();
                if (Looper.myLooper() != Looper.getMainLooper()) {
                    readOffMainThread.set(true);
                }
                return APP_URL;
            }
        };
        activity.setContentView(webView);

        final AtomicReference<String> fromBackground = new AtomicReference<>();
        final AtomicReference<Throwable> failure = new AtomicReference<>();
        CountDownLatch done = new CountDownLatch(1);

        Thread pluginThread = new Thread(() -> {
            try {
                fromBackground.set(WebViewOriginResolver.readOrigin(webView, activity));
            } catch (Throwable error) {
                failure.set(error);
            } finally {
                done.countDown();
            }
        }, "capacitor-plugin-thread-test");
        pluginThread.start();

        // Robolectric runs the test on the paused main looper: service its queue so the posted read runs.
        long deadline = System.currentTimeMillis() + 4_000L;
        while (!done.await(10, TimeUnit.MILLISECONDS)) {
            shadowOf(Looper.getMainLooper()).idle();
            assertTrue("readOrigin did not finish before the resolver timeout", System.currentTimeMillis() < deadline);
        }
        pluginThread.join(1_000L);

        Throwable error = failure.get();
        if (error != null) {
            throw new AssertionError("readOrigin failed on a background thread: " + error.getMessage(), error);
        }
        assertEquals(1, reads.get());
        assertTrue("WebView.getUrl() must run on the main thread", !readOffMainThread.get());
        assertEquals(APP_URL, fromBackground.get());
    }
}
