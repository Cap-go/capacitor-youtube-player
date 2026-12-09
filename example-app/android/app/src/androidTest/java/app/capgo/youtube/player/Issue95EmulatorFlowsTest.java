package app.capgo.youtube.player;

import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.graphics.Bitmap;
import android.webkit.WebView;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import androidx.test.platform.io.PlatformTestStorageRegistry;
import androidx.test.uiautomator.By;
import androidx.test.uiautomator.UiDevice;
import androidx.test.uiautomator.UiObject2;
import java.io.File;
import java.io.OutputStream;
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
            prepareForScreenshot();
            assertForegroundActivity("MainActivity");
            assertNoBlockingDialogBeforeScreenshot();
            saveScreenshot(INLINE_SHOT);
        }
    }

    @Test
    public void issue95_legacyFullscreenInitialize() throws Exception {
        try (ActivityScenario<MainActivity> scenario = ActivityScenario.launch(MainActivity.class)) {
            waitForInitButton(scenario);
            clearLogcat();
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
            prepareForScreenshot();
            assertForegroundActivity("YoutubePlayerActivity");
            assertNoBlockingDialogBeforeScreenshot();
            saveScreenshot(LEGACY_SHOT);
        }
    }

    private static void waitForInitButton(ActivityScenario<MainActivity> scenario) throws Exception {
        long deadline = System.currentTimeMillis() + 120_000L;
        while (System.currentTimeMillis() < deadline) {
            String ready = runJs(scenario, "window.__issue95ExampleReady === true;");
            if ("true".equals(ready)) {
                return;
            }
            Thread.sleep(500L);
        }
        throw new AssertionError("Example app JS did not finish bootstrapping in WebView");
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

    private static void clearLogcat() throws Exception {
        UiDevice.getInstance(InstrumentationRegistry.getInstrumentation()).executeShellCommand("logcat -c");
    }

    private static void waitForLogcatSubstring(String tag, String needle, long timeoutMs) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            String log = readLogcatSinceCurrentRun(device);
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
            if (readLogcatSinceCurrentRun(device).contains(needle)) {
                return;
            }
            Thread.sleep(2_000L);
        }
        throw new AssertionError("Timed out waiting for logcat containing: " + needle);
    }

    private static String readLogcatSinceCurrentRun(UiDevice device) throws Exception {
        return device.executeShellCommand("logcat -d -v brief");
    }

    private static boolean waitForResumedActivity(String activitySuffix, long timeoutMs) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            String resumed = readResumedActivityLine(device);
            if (resumedActivityMatches(resumed, activitySuffix)) {
                return true;
            }
            Thread.sleep(2_000L);
        }
        return false;
    }

    private static String readResumedActivityLine(UiDevice device) throws Exception {
        String activities = device.executeShellCommand("dumpsys activity activities");
        String topResumed = null;
        String resumed = null;
        for (String line : activities.split("\n")) {
            String trimmed = line.trim();
            if (trimmed.startsWith("topResumedActivity=")) {
                topResumed = trimmed;
            }
            if (trimmed.startsWith("mResumedActivity:")) {
                resumed = trimmed;
            }
        }
        if (topResumed != null) {
            return topResumed;
        }
        return resumed;
    }

    private static void prepareForScreenshot() throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + 15_000L;
        while (System.currentTimeMillis() < deadline) {
            dismissSystemAnrIfPresent(device);
            if (!hasSystemAnrDialog(device)) {
                return;
            }
            device.pressBack();
            Thread.sleep(500L);
        }
        throw new AssertionError("System dialog still blocking screenshot capture");
    }

    private static void dismissSystemAnrIfPresent(UiDevice device) {
        UiObject2 wait = device.findObject(By.text("Wait"));
        if (wait != null) {
            wait.click();
        }
    }

    private static void assertForegroundActivity(String activitySuffix) throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        long deadline = System.currentTimeMillis() + 30_000L;
        while (System.currentTimeMillis() < deadline) {
            dismissSystemAnrIfPresent(device);
            if (hasSystemAnrDialog(device)) {
                device.pressBack();
                Thread.sleep(500L);
                continue;
            }
            String resumed = readResumedActivityLine(device);
            if (resumedActivityMatches(resumed, activitySuffix)) {
                String foregroundPackage = device.getCurrentPackageName();
                if (TARGET_PACKAGE.equals(foregroundPackage)) {
                    return;
                }
            }
            Thread.sleep(500L);
        }
        throw new AssertionError(
                "Resumed activity not stable for screenshot: "
                        + readResumedActivityLine(device)
                        + " expected="
                        + activitySuffix);
    }

    private static void assertNoBlockingDialogBeforeScreenshot() throws Exception {
        UiDevice device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
        prepareForScreenshot();
        if (hasSystemAnrDialog(device)) {
            throw new AssertionError("System ANR dialog still visible immediately before screenshot");
        }
        String foregroundPackage = device.getCurrentPackageName();
        if (!TARGET_PACKAGE.equals(foregroundPackage)) {
            throw new AssertionError(
                    "Unexpected foreground package before screenshot: "
                            + foregroundPackage
                            + " resumed="
                            + readResumedActivityLine(device));
        }
    }

    private static boolean hasSystemAnrDialog(UiDevice device) {
        return device.hasObject(By.textContains("isn't responding"));
    }

    private static boolean resumedActivityMatches(String resumed, String activitySuffix) {
        return resumed != null
                && resumed.contains(activitySuffix)
                && resumed.contains(TARGET_PACKAGE)
                && !resumed.contains("com.google.android.apps.nexuslauncher");
    }

    private static void assertJsContains(ActivityScenario<MainActivity> scenario, String script, String needle)
            throws Exception {
        String value = runJs(scenario, script);
        assertTrue("Expected JS value to contain \"" + needle + "\" but was: " + value, value.contains(needle));
    }

    private static void saveScreenshot(String filename) throws Exception {
        Bitmap screen = InstrumentationRegistry.getInstrumentation().getUiAutomation().takeScreenshot();
        assertNotNull("UiAutomation.takeScreenshot returned null for " + filename, screen);
        try (OutputStream out = PlatformTestStorageRegistry.getInstance().openOutputFile(filename)) {
            assertTrue("Failed to compress screenshot " + filename, screen.compress(Bitmap.CompressFormat.PNG, 100, out));
            out.flush();
        } finally {
            screen.recycle();
        }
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