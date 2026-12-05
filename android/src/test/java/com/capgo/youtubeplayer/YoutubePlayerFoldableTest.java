package com.capgo.youtubeplayer;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import com.getcapacitor.JSObject;
import java.io.File;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;
import javax.xml.parsers.DocumentBuilderFactory;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

@RunWith(RobolectricTestRunner.class)
public class YoutubePlayerFoldableTest {

    private static final String ANDROID_NS = "http://schemas.android.com/apk/res/android";

    @Test
    public void applyFrameWorksWhenParentReplacedTheFrameLayoutParams() {
        // Capacitor hosts the WebView in a CoordinatorLayout, which (like LinearLayout here) swaps the
        // FrameLayout.LayoutParams set at creation for its own MarginLayoutParams subclass.
        LinearLayout parent = new LinearLayout(RuntimeEnvironment.getApplication());
        View container = new View(RuntimeEnvironment.getApplication());
        container.setLayoutParams(new FrameLayout.LayoutParams(100, 100));
        parent.addView(container);
        assertFalse(container.getLayoutParams() instanceof FrameLayout.LayoutParams);

        YoutubePlayerOverlayManager.applyFrame(container, new YoutubePlayerFrame(10f, 20f, 300f, 250f), 2f);

        ViewGroup.MarginLayoutParams params = (ViewGroup.MarginLayoutParams) container.getLayoutParams();
        assertEquals(600, params.width);
        assertEquals(500, params.height);
        assertEquals(20, params.leftMargin);
        assertEquals(40, params.topMargin);
    }

    @Test
    public void applyFrameUsesCurrentDensity() {
        View container = new View(RuntimeEnvironment.getApplication());
        container.setLayoutParams(new FrameLayout.LayoutParams(1, 1));

        YoutubePlayerOverlayManager.applyFrame(container, new YoutubePlayerFrame(0f, 0f, 400f, 225f), 2.625f);

        ViewGroup.MarginLayoutParams params = (ViewGroup.MarginLayoutParams) container.getLayoutParams();
        assertEquals(1050, params.width);
        assertEquals(591, params.height);
    }

    @Test
    public void fullscreenActivityHandlesFoldConfigChangesItself() throws Exception {
        File manifest = new File("src/main/AndroidManifest.xml");
        assertTrue("manifest not found at " + manifest.getAbsolutePath(), manifest.exists());
        DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
        factory.setNamespaceAware(true);
        Document document = factory.newDocumentBuilder().parse(manifest);
        NodeList activities = document.getElementsByTagName("activity");

        String configChanges = null;
        for (int i = 0; i < activities.getLength(); i++) {
            Element activity = (Element) activities.item(i);
            if (activity.getAttributeNS(ANDROID_NS, "name").endsWith("YoutubePlayerActivity")) {
                configChanges = activity.getAttributeNS(ANDROID_NS, "configChanges");
            }
        }

        assertNotNull("YoutubePlayerActivity not declared", configChanges);
        Set<String> flags = new HashSet<>(Arrays.asList(configChanges.split("\\|")));
        // Folding/unfolding changes screenSize, smallestScreenSize and screenLayout; without all of them
        // the activity is recreated and the video restarts from 0.
        for (String required : new String[] { "orientation", "screenSize", "smallestScreenSize", "screenLayout" }) {
            assertTrue("configChanges is missing " + required + ": " + configChanges, flags.contains(required));
        }
    }

    @Test
    public void legacyLaunchOnlyReactsToItsOwnSignals() {
        JSObject ready = new JSObject();
        ready.put("message", "ready");
        ready.put(YoutubePlayerActivity.EXTRA_LAUNCH_ID, "launch-2");
        JSObject staleReady = new JSObject();
        staleReady.put(YoutubePlayerActivity.EXTRA_LAUNCH_ID, "launch-1");

        assertEquals(YoutubePlayerActivity.LaunchEvent.READY, YoutubePlayerActivity.classify(ready, "launch-2"));
        assertEquals(
            YoutubePlayerActivity.LaunchEvent.CLOSED,
            YoutubePlayerActivity.classify(new YoutubePlayerActivity.ActivityDestroyedSignal("launch-2"), "launch-2")
        );
        // The bus replays its last message to new subscribers: a stale signal must not settle a new launch.
        assertEquals(YoutubePlayerActivity.LaunchEvent.IGNORED, YoutubePlayerActivity.classify(staleReady, "launch-2"));
        assertEquals(
            YoutubePlayerActivity.LaunchEvent.IGNORED,
            YoutubePlayerActivity.classify(new YoutubePlayerActivity.ActivityDestroyedSignal("launch-1"), "launch-2")
        );
        assertEquals(YoutubePlayerActivity.LaunchEvent.IGNORED, YoutubePlayerActivity.classify("other", "launch-2"));
    }

    @Test
    public void recreationForConfigChangeDoesNotCloseThePendingLaunch() {
        // Recreated for a configuration change: the new instance keeps the intent (same launch id)
        // and publishes ready itself, so the launch must stay pending.
        assertFalse(YoutubePlayerActivity.shouldSignalClosed(true));
        // Back / finish / system kill: the launch is settled as closed.
        assertTrue(YoutubePlayerActivity.shouldSignalClosed(false));
    }
}
