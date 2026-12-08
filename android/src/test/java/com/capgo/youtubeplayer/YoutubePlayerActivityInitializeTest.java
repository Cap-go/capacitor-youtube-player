package com.capgo.youtubeplayer;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.content.Intent;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.listeners.AbstractYouTubePlayerListener;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.options.IFramePlayerOptions;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.views.YouTubePlayerView;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.android.controller.ActivityController;
import org.robolectric.annotation.Config;

/**
 * Reproduction (issue #95, legacy fullscreen): YoutubePlayerActivity.onCreate used to call
 * YouTubePlayerView.initialize while enableAutomaticInitialization stayed true (android-youtube-player
 * 12.1.2), which threw IllegalStateException and crashed the app.
 */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 36)
public class YoutubePlayerActivityInitializeTest {

    @Test
    public void freshYouTubePlayerView_rejectsManualInitializeUntilConfigured() {
        YouTubePlayerView view = new YouTubePlayerView(RuntimeEnvironment.getApplication());
        IFramePlayerOptions options = new IFramePlayerOptions.Builder().controls(1).fullscreen(1).build();

        IllegalStateException failure = null;
        try {
            view.initialize(new AbstractYouTubePlayerListener() {}, options);
        } catch (IllegalStateException error) {
            failure = error;
        }

        assertNotNull(failure);
        assertTrue(failure.getMessage().contains("enableAutomaticInitialization"));
    }

    @Test
    public void createLegacyPlayerView_disablesAutomaticInitializationAtConstruction() {
        YouTubePlayerView view = YoutubePlayerActivity.createLegacyPlayerView(RuntimeEnvironment.getApplication());
        // The constructor reads this flag from the XML attribute and only auto-initializes when it is true,
        // so false here proves the constructor skipped its own initialize() call.
        assertFalse(view.getEnableAutomaticInitialization());
    }

    @Test
    public void createLegacyPlayerView_allowsManualInitializeWithoutAutomaticInitError() {
        YouTubePlayerView view = YoutubePlayerActivity.createLegacyPlayerView(RuntimeEnvironment.getApplication());
        IFramePlayerOptions options = new IFramePlayerOptions.Builder().controls(1).fullscreen(1).build();

        RuntimeException failure = null;
        try {
            view.initialize(new AbstractYouTubePlayerListener() {}, options);
        } catch (RuntimeException error) {
            failure = error;
        }

        if (failure instanceof IllegalStateException && failure.getMessage() != null) {
            assertFalse(failure.getMessage().contains("enableAutomaticInitialization"));
        }
    }

    @Test
    public void activityCreation_withLaunchExtras_completesWithoutInitializationError() {
        Intent intent = new Intent(RuntimeEnvironment.getApplication(), YoutubePlayerActivity.class);
        intent.putExtra("videoId", "dQw4w9WgXcQ");
        intent.putExtra("playerId", "legacy-player");
        intent.putExtra("fullscreen", true);

        ActivityController<YoutubePlayerActivity> controller = Robolectric.buildActivity(YoutubePlayerActivity.class, intent);
        try {
            YoutubePlayerActivity activity = controller.setup().get();
            assertTrue(YoutubePlayerActivity.matchesPlayerId("legacy-player"));
            assertNotNull(activity.findViewById(R.id.capgo_youtube_legacy_player_view));
        } finally {
            controller.pause().stop().destroy();
        }
    }
}
