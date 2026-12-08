package app.capgo.youtube.player;

import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.webkit.WebView;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import androidx.test.uiautomator.UiDevice;
import java.io.File;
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

    @Test
    public void issue95_inlineInitialize() throws Exception {
        try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
            waitForInitButton(scenario);
            runJs(scenario, "document.getElementById('initButton').click();");
            waitForStatus(scenario, "ready");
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

    private static void saveScreenshot(String filename) throws Exception {
        File dir = InstrumentationRegistry.getInstrumentation().getTargetContext().getExternalFilesDir(PROOF_DIR);
        if (dir == null) {
            throw new AssertionError("External proof dir unavailable");
        }
        dir.mkdirs();
        File file = new File(dir, filename);
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        assertTrue("Failed to save screenshot " + filename, device.takeScreenshot(file));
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