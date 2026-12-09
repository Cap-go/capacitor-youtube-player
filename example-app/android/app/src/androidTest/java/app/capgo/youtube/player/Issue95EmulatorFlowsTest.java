package app.capgo.youtube.player;

import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.content.Context;
import android.graphics.Bitmap;
import android.webkit.WebView;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import androidx.test.uiautomator.UiDevice;
import java.io.File;
import java.io.FileOutputStream;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public class Issue95EmulatorFlowsTest {

    public static final String PROOF_DIR = "issue95-proof";
    public static final String INLINE_SHOT = "issue-95-inline.png";
    public static final String LEGACY_SHOT = "issue-95-legacy-fullscreen.png";

    private static final long PLAYER_READY_TIMEOUT_MS = 120_000L;
    private static final String LEGACY_INIT_MESSAGE = "Youtube Player View initialized.";
    private static final String TARGET_PACKAGE = "app.capgo.youtube.player";
    private static final long MIN_SCREENSHOT_BYTES = 10_000L;

    @Test
    public void issue95_inlineInitialize() throws Exception {
        try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
            waitForInitButton(scenario);
            runJs(scenario, "document.getElementById('initButton').click();");
            waitForStatus(scenario, "ready");
            assertJsContains(scenario, "document.getElementById('statusText').textContent", "ready");
            Thread.sleep(2_000L);
            assertForegroundActivity("MainActivity");
            saveScreenshot(INLINE_SHOT);
        }
    }

    @Test
    public void issue95_legacyFullscreenInitialize() throws Exception {
        try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
            waitForInitButton(scenario);
            runJs(
                    scenario,
                    "var s=document.getElementById('displayMode'); s.value='fullscreen';"
                            + " s.dispatchEvent(new Event('change',{bubbles:true}));"
                            + " document.getElementById('initButton').click();");
            assertTrue(
                    "YoutubePlayerActivity did not resume",
                    waitForResumedActivity("YoutubePlayerActivity", PLAYER_READY_TIMEOUT_MS));
            waitForLogcatSubstring("YoutubePlayerActivity", "Player ready, loading video", PLAYER_READY_TIMEOUT_MS);
            waitForLogcatContains(LEGACY_INIT_MESSAGE, PLAYER_READY_TIMEOUT_MS);
            Thread.sleep(2_000L);
            assertForegroundActivity("YoutubePlayerActivity");
            saveScreenshot(LEGACY_SHOT);
        }
    }

    private static void waitForInitButton(ActivityScenario<MainActivity> scenario) throws Exception {
        long deadline = System.currentTimeMillis() + 60_000L;
        while (System.currentTimeMillis() < deadline) {
            String ready = runJs(scenario, "Boolean(document.getElementById('initButton'));");
            if ("true".equals(ready)) {
                return;
            }
            Thread.sleep(500L);
        }
        throw new AssertionError("initButton not found in WebView");
    }

    private static void waitForStatus(ActivityScenario<MainActivity> scenario, String needle) throws Exception {
        long deadline = System.currentTimeMillis() + PLAYER_READY_TIMEOUT_MS;
        while (System.currentTimeMillis() < deadline) {
            String status = runJs(scenario, "document.getElementById('statusText').textContent");
            assertNotNull(status);
            if (status.contains(needle)) {
                return;
            }
            if (status.contains("error") || status.contains("failed")) {
                throw new AssertionError("Player status: " + status);
            }
            Thread.sleep(1_000L);
        }
        throw new AssertionError("Timed out waiting for status containing: " + needle);
    }

    private static void waitForLogcatSubstring(String tag, String needle, long timeoutMs) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            String log = device.executeShellCommand("logcat -d");
            if (log.contains(tag) && log.contains(needle)) {
                return;
            }
            Thread.sleep(2_000L);
        }
        throw new AssertionError("Timed out waiting for logcat containing: " + needle);
    }

    private static void waitForLogcatContains(String needle, long timeoutMs) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            if (device.executeShellCommand("logcat -d").contains(needle)) {
                return;
            }
            Thread.sleep(2_000L);
        }
        throw new AssertionError("Timed out waiting for logcat containing: " + needle);
    }

    private static boolean waitForResumedActivity(String activitySuffix, long timeoutMs) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            String top = device.executeShellCommand("dumpsys activity top");
            if (top.contains(activitySuffix)) {
                return true;
            }
            String activities = device.executeShellCommand("dumpsys activity activities");
            for (String line : activities.split("\n")) {
                if (line.contains("mResumedActivity") && line.contains(activitySuffix)) {
                    return true;
                }
            }
            Thread.sleep(2_000L);
        }
        return false;
    }

    private static void assertForegroundActivity(String activitySuffix) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        String top = device.executeShellCommand("dumpsys activity top");
        assertTrue(
                "Expected foreground activity containing " + activitySuffix + " and " + TARGET_PACKAGE + ":\n" + top,
                top.contains(activitySuffix) && top.contains(TARGET_PACKAGE));
        assertTrue(
                "Launcher must not be the foreground activity during capture:\n" + top,
                !top.contains("com.google.android.apps.nexuslauncher") || top.contains(activitySuffix));
    }

    private static void assertJsContains(ActivityScenario<MainActivity> scenario, String script, String needle)
            throws Exception {
        String value = runJs(scenario, script);
        assertTrue("Expected JS value to contain \"" + needle + "\" but was: " + value, value.contains(needle));
    }

    private static void saveScreenshot(String filename) throws Exception {
        Context storage = InstrumentationRegistry.getInstrumentation().getContext();
        File dir = new File(storage.getExternalFilesDir(null), PROOF_DIR);
        if (dir == null) {
            dir = new File(storage.getFilesDir(), PROOF_DIR);
        }
        dir.mkdirs();
        File file = new File(dir, filename);
        Bitmap screen = InstrumentationRegistry.getInstrumentation().getUiAutomation().takeScreenshot();
        assertNotNull("UiAutomation.takeScreenshot returned null for " + filename, screen);
        try (FileOutputStream out = new FileOutputStream(file)) {
            assertTrue("Failed to compress screenshot " + filename, screen.compress(Bitmap.CompressFormat.PNG, 100, out));
            out.flush();
        } finally {
            screen.recycle();
        }
        assertTrue(
                "Screenshot too small (likely not real UI): " + file.length() + " bytes",
                file.length() >= MIN_SCREENSHOT_BYTES);
    }

    private static String runJs(ActivityScenario<MainActivity> scenario, String script) throws Exception {
        CountDownLatch latch = new CountDownLatch(1);
        AtomicReference<String> value = new AtomicReference<>();
        AtomicReference<Exception> failure = new AtomicReference<>();
        scenario.onActivity(
                activity -> {
                    try {
                        WebView webView = activity.getBridge().getWebView();
                        webView.post(
                                () ->
                                        webView.evaluateJavascript(
                                                script,
                                                result -> {
                                                    value.set(unquoteJs(result));
                                                    latch.countDown();
                                                }));
                    } catch (Exception error) {
                        failure.set(error);
                        latch.countDown();
                    }
                });
        assertTrue("JS did not finish in time", latch.await(30, TimeUnit.SECONDS));
        if (failure.get() != null) {
            throw failure.get();
        }
        return value.get();
    }

    private static String unquoteJs(String raw) {
        if (raw == null || "null".equals(raw)) {
            return "";
        }
        if (raw.length() >= 2 && raw.startsWith("\"") && raw.endsWith("\"")) {
            return raw.substring(1, raw.length() - 1).replace("\\\"", "\"").replace("\\\\", "\\");
        }
        return raw;
    }
}