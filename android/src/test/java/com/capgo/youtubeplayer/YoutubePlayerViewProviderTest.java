package com.capgo.youtubeplayer;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;

import android.webkit.WebView;
import app.capgo.nativesurface.core.NativeSurfaceRegistry;
import com.getcapacitor.JSObject;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.json.JSONObject;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;

@RunWith(RobolectricTestRunner.class)
public class YoutubePlayerViewProviderTest {

    @Test
    public void testViewTypeConstant() {
        YoutubePlayerViewProvider provider = new YoutubePlayerViewProvider(null, () -> "https://localhost");
        assertEquals("youtube-player", YoutubePlayerViewProvider.VIEW_TYPE);
        assertEquals("youtube-player", provider.getViewType());
    }

    @Test
    public void testBuildPlayerVarsDefaults() throws Exception {
        String json = YoutubePlayerViewProvider.buildPlayerVarsJson(
            Collections.singletonMap("videoId", "M7lc1UVf-VE"),
            "M7lc1UVf-VE",
            "https://localhost"
        );
        JSONObject vars = new JSONObject(json);
        assertEquals(1, vars.getInt("playsinline"));
        assertEquals(1, vars.getInt("enablejsapi"));
        assertEquals(1, vars.getInt("controls"));
        assertEquals(0, vars.getInt("autoplay"));
        assertEquals("https://localhost", vars.getString("origin"));
        assertFalse(vars.has("loop"));
        assertFalse(vars.has("mute"));
        assertFalse(vars.has("start"));
    }

    @Test
    public void testBuildPlayerVarsCustomOptions() throws Exception {
        Map<String, String> options = new HashMap<>();
        options.put("videoId", "M7lc1UVf-VE");
        options.put("autoplay", "1");
        options.put("controls", "false");
        options.put("loop", "true");
        options.put("mute", "1");
        options.put("startSeconds", "42.9");

        String json = YoutubePlayerViewProvider.buildPlayerVarsJson(options, "M7lc1UVf-VE", "https://capgo.app");
        JSONObject vars = new JSONObject(json);
        assertEquals(1, vars.getInt("autoplay"));
        assertEquals(0, vars.getInt("controls"));
        assertEquals(1, vars.getInt("loop"));
        assertEquals("M7lc1UVf-VE", vars.getString("playlist"));
        assertEquals(1, vars.getInt("mute"));
        assertEquals(42, vars.getInt("start"));
        assertEquals("https://capgo.app", vars.getString("origin"));
    }

    @Test
    public void testResolveOriginAndBaseUrl() {
        assertEquals("https://capgo.app", YoutubePlayerViewProvider.resolveOrigin("https://capgo.app/path?a=1", "https://localhost"));
        assertEquals("http://localhost:3000", YoutubePlayerViewProvider.resolveOrigin(null, "http://localhost:3000/app"));
        assertEquals("https://localhost", YoutubePlayerViewProvider.resolveOrigin("capacitor://localhost", "invalid"));
        assertEquals("https://localhost/", YoutubePlayerViewProvider.resolveBaseUrl("https://localhost"));
    }

    @Test
    public void testHtmlEscapesClosingScriptTagInVideoId() {
        String videoId = "x</script><script>alert(1)</script><!--";
        Map<String, String> options = new HashMap<>();
        options.put("loop", "1");
        String vars = YoutubePlayerViewProvider.buildPlayerVarsJson(options, videoId, "https://localhost");
        String html = YoutubePlayerHtmlBuilder.build(videoId, videoId, vars, "https://localhost");
        String safeHtml = YoutubePlayerHtmlBuilder.build("x", "x", "{}", "https://localhost");

        assertEquals(safeHtml.split("</script>", -1).length, html.split("</script>", -1).length);
        assertEquals(safeHtml.split("<script", -1).length, html.split("<script", -1).length);
        assertFalse(html.contains("<!--"));
        assertTrue(html.contains("videoId:'x\\u003C/script\\u003E"));
    }

    @Test
    public void testPauseBeforeReadyIsReplayedOnceReady() {
        List<String> events = new ArrayList<>();
        YoutubePlayerViewProvider provider = new YoutubePlayerViewProvider((type, data) -> events.add(type), () -> "https://localhost");
        WebView webView = (WebView) provider.createView(RuntimeEnvironment.getApplication(), "feed-1", Collections.emptyMap());

        provider.pauseAll();
        provider.onPlayerEvent("feed-1", "playerReady", new JSObject());
        assertEquals(Collections.singletonList("playerReady"), events);
        assertTrue(provider.pendingPauses.isEmpty());

        provider.pauseAll();
        assertTrue(provider.pendingPauses.contains("feed-1"));
        provider.destroyView("feed-1", webView);
        assertTrue(provider.pendingPauses.isEmpty());
    }

    @Test
    public void testHtmlRetainsPauseRequestedBeforeReady() {
        String html = YoutubePlayerHtmlBuilder.build("x", "x", "{}", "https://localhost");
        assertTrue(html.contains("else{window.pauseRequested=true;}"));
        assertTrue(html.contains("if(window.pauseRequested){vars.autoplay=0;}player=new YT.Player"));
        assertTrue(html.contains("if(window.pauseRequested){window.pauseRequested=false;player.pauseVideo();}"));
    }

    @Test
    public void testRegisterViewProviderInRegistry() {
        YoutubePlayerViewProvider provider = new YoutubePlayerViewProvider(null, () -> "https://localhost");
        NativeSurfaceRegistry.registerViewProvider(provider);
        assertNotNull(NativeSurfaceRegistry.viewProvider("youtube-player"));
        assertSame(provider, NativeSurfaceRegistry.viewProvider("youtube-player"));
    }
}
