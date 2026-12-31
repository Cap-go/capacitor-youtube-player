package com.capgo.youtubeplayer;

import app.capgo.nativesurface.core.NativeSurfaceRegistry;
import app.capgo.nativesurface.plugin.CapacitorNativeSurfacePlugin;
import com.getcapacitor.Bridge;

final class YoutubeSurfaceRegistration {

    private YoutubeSurfaceRegistration() {}

    static void register(Bridge bridge, YoutubePlayerViewProvider provider) {
        // Apps turn this on with plugins.YoutubePlayer.nativeSurface; they never register NativeSurface themselves.
        CapacitorNativeSurfacePlugin.ensureRegistered(bridge);
        NativeSurfaceRegistry.registerViewProvider(provider);
    }
}
