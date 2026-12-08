package com.capgo.youtubeplayer;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNotNull;

import android.app.Activity;
import android.webkit.WebView;
import java.util.concurrent.CountDownLatch;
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
    public void readOrigin_fromBackgroundThread_usesMainThreadWithoutThrowing() throws Exception {
        ActivityController<Activity> controller = Robolectric.buildActivity(Activity.class);
        Activity activity = controller.setup().get();
        WebView webView = new WebView(activity);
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
        done.await();

        assertNotNull("origin should be resolved on a background thread", fromBackground.get());
        Throwable error = failure.get();
        if (error != null) {
            throw new AssertionError("readOrigin must not call WebView off the UI thread: " + error.getMessage(), error);
        }
        assertEquals(WebViewOriginResolver.DEFAULT_ORIGIN, fromBackground.get());
    }
}
