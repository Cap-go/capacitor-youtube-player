package com.capgo.youtubeplayer;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;

import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.listeners.AbstractYouTubePlayerListener;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.options.IFramePlayerOptions;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.views.YouTubePlayerView;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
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
    public void configureLegacyPlayerView_disablesAutomaticInitializationBeforeInitialize() {
        YouTubePlayerView view = spy(new YouTubePlayerView(RuntimeEnvironment.getApplication()));
        YoutubePlayerActivity.configureLegacyPlayerView(view);
        verify(view).setEnableAutomaticInitialization(false);
    }

    @Test
    public void configureLegacyPlayerView_allowsManualInitializeWithoutAutomaticInitError() {
        YouTubePlayerView view = new YouTubePlayerView(RuntimeEnvironment.getApplication());
        YoutubePlayerActivity.configureLegacyPlayerView(view);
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
}
