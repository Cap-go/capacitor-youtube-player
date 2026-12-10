package com.capgo.youtubeplayer;

import android.content.Context;
import android.os.Bundle;
import android.util.Log;
import android.view.LayoutInflater;
import android.view.View;
import android.view.WindowManager;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.appcompat.app.AppCompatActivity;
import com.getcapacitor.JSObject;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.PlayerConstants;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.YouTubePlayer;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.listeners.AbstractYouTubePlayerListener;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.options.IFramePlayerOptions;
import com.pierfrancescosoffritti.androidyoutubeplayer.core.player.views.YouTubePlayerView;

public class YoutubePlayerActivity extends AppCompatActivity {

    private static final String TAG = "YoutubePlayerActivity";
    private YouTubePlayerView youTubePlayerView;
    private YouTubePlayer youTubePlayer;
    private String videoId;
    private String playerId;
    private String launchId;

    static final String EXTRA_LAUNCH_ID = "launchId";

    /** Outcome of a bus message for the legacy launch identified by a launch id. */
    enum LaunchEvent {
        READY,
        CLOSED,
        IGNORED
    }

    /**
     * Maps a bus message to the legacy launch it belongs to. The bus replays its last message to
     * new subscribers, so messages from an earlier activity (ready or destroyed) must not settle
     * a newer launch.
     */
    static LaunchEvent classify(@Nullable Object message, @Nullable String launchId) {
        if (launchId == null || message == null) {
            return LaunchEvent.IGNORED;
        }
        if (message instanceof ActivityDestroyedSignal) {
            return launchId.equals(((ActivityDestroyedSignal) message).launchId) ? LaunchEvent.CLOSED : LaunchEvent.IGNORED;
        }
        if (message instanceof JSObject) {
            return launchId.equals(((JSObject) message).getString(EXTRA_LAUNCH_ID)) ? LaunchEvent.READY : LaunchEvent.IGNORED;
        }
        return LaunchEvent.IGNORED;
    }

    /**
     * A destroy caused by a configuration change (one not declared in configChanges) is followed by
     * a new instance of this activity with the same intent, hence the same launch id, which will
     * publish its own ready signal. Only a real close may settle the pending launch as closed.
     */
    static boolean shouldSignalClosed(boolean isChangingConfigurations) {
        return !isChangingConfigurations;
    }

    private static YoutubePlayerActivity currentInstance;

    /** Returns the current active player instance, or null if not ready. */
    @Nullable
    static YouTubePlayer getCurrentPlayer() {
        if (currentInstance != null) {
            return currentInstance.youTubePlayer;
        }
        return null;
    }

    @Nullable
    static String getCurrentPlayerId() {
        if (currentInstance != null) {
            return currentInstance.playerId;
        }
        return null;
    }

    static boolean matchesPlayerId(@Nullable String playerId) {
        return playerId != null && playerId.equals(getCurrentPlayerId());
    }

    /**
     * android-youtube-player 12.x starts automatic initialization inside the YouTubePlayerView constructor
     * unless the enableAutomaticInitialization XML attribute is false. Setting the property after
     * construction does not cancel that work and leaks a network callback, so the view is inflated from a
     * layout that disables it before the manual initialize() call.
     */
    @NonNull
    static YouTubePlayerView createLegacyPlayerView(@NonNull Context context) {
        return (YouTubePlayerView) LayoutInflater.from(context).inflate(R.layout.capgo_youtube_legacy_player, null, false);
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        currentInstance = this;

        videoId = getIntent().getStringExtra("videoId");
        playerId = getIntent().getStringExtra("playerId");
        launchId = getIntent().getStringExtra(EXTRA_LAUNCH_ID);
        boolean startFullscreen = getIntent().getBooleanExtra("fullscreen", true);

        Log.d(TAG, "Creating player for videoId: " + videoId + ", playerId: " + playerId + ", fullscreen: " + startFullscreen);

        if (startFullscreen) {
            enterFullscreen();
        }

        youTubePlayerView = createLegacyPlayerView(this);
        setContentView(youTubePlayerView);
        getLifecycle().addObserver(youTubePlayerView);

        IFramePlayerOptions iFramePlayerOptions = new IFramePlayerOptions.Builder().controls(1).fullscreen(1).build();

        youTubePlayerView.initialize(
            new AbstractYouTubePlayerListener() {
                @Override
                public void onReady(@NonNull YouTubePlayer player) {
                    youTubePlayer = player;
                    Log.d(TAG, "Player ready, loading video: " + videoId);

                    JSObject result = new JSObject();
                    result.put("message", "Youtube Player View initialized.");
                    result.put(EXTRA_LAUNCH_ID, launchId);
                    RxBus.publish(result);

                    player.loadVideo(videoId, 0f);
                }

                @Override
                public void onStateChange(@NonNull YouTubePlayer player, @NonNull PlayerConstants.PlayerState state) {
                    Log.d(TAG, "Player state changed: " + state.name());
                    if (state == PlayerConstants.PlayerState.ENDED) {
                        finish();
                    }
                }

                @Override
                public void onError(@NonNull YouTubePlayer player, @NonNull PlayerConstants.PlayerError error) {
                    Log.e(TAG, "Player error: " + error.name());
                }
            },
            iFramePlayerOptions
        );
    }

    private void enterFullscreen() {
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow()
            .getDecorView()
            .setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE |
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION |
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN |
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION |
                    View.SYSTEM_UI_FLAG_FULLSCREEN |
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            );
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        if (currentInstance == this) {
            currentInstance = null;
        }
        if (shouldSignalClosed(isChangingConfigurations())) {
            RxBus.publish(new ActivityDestroyedSignal(launchId));
        }
        if (youTubePlayerView != null) {
            youTubePlayerView.release();
        }
    }

    @Override
    public void onBackPressed() {
        super.onBackPressed();
    }

    /** Marker published when the fullscreen activity is destroyed. */
    static final class ActivityDestroyedSignal {

        @Nullable
        final String launchId;

        ActivityDestroyedSignal(@Nullable String launchId) {
            this.launchId = launchId;
        }
    }
}
