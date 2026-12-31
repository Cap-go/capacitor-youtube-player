package com.capgo.youtubeplayer;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import java.util.function.Supplier;

/** Built without Native Surface: no inline YoutubePlayerSurface views exist. */
final class YoutubePlayerViewProvider {

    YoutubePlayerViewProvider(@Nullable YoutubePlayerJsBridge.EventEmitter eventEmitter, @NonNull Supplier<String> originSupplier) {}

    void detach() {}

    void pauseAll() {}
}
