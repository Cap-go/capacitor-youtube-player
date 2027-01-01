package com.capgo.youtubeplayer;

import app.capgo.nativesurface.core.NativeSurfaceRegistry;
import app.capgo.nativesurface.plugin.CapacitorNativeSurfacePlugin;
import com.getcapacitor.Bridge;

final class YoutubeSurfaceRegistration {

    private YoutubeSurfaceRegistration() {}

    static void register(Bridge bridge, YoutubePlayerViewProvider provider) {
        // Apps turn this on with plugins.YoutubePlayer.nativeSurface; they never register NativeSurface themselves.
        // Same as CapacitorNativeSurfacePlugin.ensureRegistered (Native Surface 9.1.0+), written out so it also
        // compiles when an app still links an older 9.0.x Native Surface.
        if (bridge != null && bridge.getPlugin("NativeSurface") == null) {
            bridge.registerPlugin(CapacitorNativeSurfacePlugin.class);
        }
        NativeSurfaceRegistry.registerViewProvider(provider);
    }
}
