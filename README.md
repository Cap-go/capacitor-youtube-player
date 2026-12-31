# @capgo/capacitor-youtube-player

Embed YouTube videos and playlists in your Capacitor app, with native inline players on iOS and Android and the YouTube IFrame API on web.

<a href="https://capgo.app/?ref=plugin_youtube_player"><img src="https://capgo.app/readme-banner.svg?repo=Cap-go/capacitor-youtube-player" alt="Capgo - Build Capacitor apps with AI, ship updates instantly" /></a>

<div align="center">
  <p><b>Capgo</b>: push fixes to your Capacitor users in minutes, build signed iOS and Android apps without a Mac, and roll back in one click.</p>
  <h2><a href="https://capgo.app/register/?ref=plugin_youtube_player">➡️ Get started for free</a></h2>
  <p>14-day free trial</p>
</div>

> 🤖 **Building with an AI coding agent?** Install [Capgo skills](https://capgo.app/skills/?ref=plugin_youtube_player) so Claude Code, Codex, Cursor, Copilot, or Gemini CLI know how to install and use `@capgo/capacitor-youtube-player` in your Capacitor app: `npx skills add Cap-go/capgo-skills`. Then ask your agent: *"Add @capgo/capacitor-youtube-player to my Capacitor app and wire it up."* [Agent setup guides](https://capgo.app/agents/?ref=plugin_youtube_player) · [Hosted MCP](https://capgo.app/docs/ai/mcp/?ref=plugin_youtube_player)

<p align="center">
  <img src="https://raw.githubusercontent.com/Cap-go/capacitor-youtube-player/main/assets/github-social-preview.png" alt="@capgo/capacitor-youtube-player for Capacitor apps" width="300" />
</p>

## Built and maintained with AI

We build, improve and fix our plugins with heavy use of AI, so issues usually get fixed in under a day and pull requests get feedback the same day. A human still reviews, tests and merges 50+ pull requests daily.

- Most plugin issues get a fix pull request the same day, often within a couple of hours, and are usually resolved in one to two days.
- Every pull request goes through our AI review system, usually within minutes.
- Our AI pre-checks tests, code review, conventions and security, then a human reviews, tests and merges.
- A human, Martin, reviews, tests and merges 50+ pull requests every day.
- In the last 90 days, 95% of plugin issues were resolved.

[Learn more about how we build with AI](https://capgo.app/docs/plugins/ai-engineering/)

## Key features

- **Foldable ready**: tested on iPhone Duo. See [Foldables, tablets and split screen](#foldables-tablets-and-split-screen).
- **Players**: `initialize()` or `createPlayer()`, `setPlayerFrame()` for native inline players, and `destroy()`.
- **Playback**: `playVideo()`, `pauseVideo()`, `stopVideo()` and `seekTo()`.
- **Load content**: by video ID, by URL, or as a playlist with `nextVideo()` and `previousVideo()`.
- **Events**: ready, state change, error, current time, playback rate and fullscreen change.
- **Platforms**: iOS, Android and Web. Android uses android-youtube-player.

## Documentation

The most complete doc is available here: https://capgo.app/docs/plugins/youtube-player/

## Compatibility

| Plugin version | Capacitor compatibility | Maintained |
| -------------- | ----------------------- | ---------- |
| v9.\*.\* | v9.\*.\* | ✅ |
| v8.\*.\* | v8.\*.\* | On demand |
| v7.\*.\*       | v7.\*.\*                | On demand  |
| v6.\*.\*       | v6.\*.\*                | ❌         |
| v5.\*.\*       | v5.\*.\*                | ❌         |

> **Note:** The major version of this plugin follows the major version of Capacitor. Use the version that matches your Capacitor installation (e.g., plugin v9 for Capacitor 9). Only the latest major version is actively maintained.

## Migrating from v8 to v9

v9 of `@capgo/capacitor-youtube-player` targets Capacitor 9. Update Capacitor and this plugin together, then sync the native projects:

```bash
npm install @capacitor/core@^9.0.0 @capacitor/cli@^9.0.0 @capacitor/ios@^9.0.0 @capacitor/android@^9.0.0 @capgo/capacitor-youtube-player@^9.0.0
npx cap sync
```

Capacitor 9 needs Node.js 24+, iOS 16+ (Xcode 27) and Android minSdk 26 / compileSdk 37. Follow the official [Capacitor 9 update guide](https://capacitorjs.com/docs/updating/9-0) for the app side changes.

No plugin API was removed: the JavaScript API of v9 is the same as v8.

## Foldables, tablets and split screen

Fullscreen players re-lay out when the device folds or unfolds. Inline players stay on the frame you set, so call `setPlayerFrame` with the new position and size after a fold, unfold, window resize or layout change. A `ResizeObserver` on the player's box (as the example app uses) catches size changes; a fold can also move a fixed-size box, so re-read its position from a window `resize` listener too.

- **iPhone Duo**: tested on the iPhone Duo simulator (iOS 27.2) on the folded cover screen, the unfolded inner screen, and through a live fold and unfold.
- **Android foldables (Galaxy Z Fold, Pixel Fold), tablets and multi-window**: the legacy fullscreen player keeps playing through a fold instead of restarting the video.

## Install

You can use our AI-Assisted Setup to install the plugin. Add the Capgo skills to your AI tool using the following command:

```bash
npx skills add https://github.com/cap-go/capacitor-skills --skill capacitor-plugins
```

Then use the following prompt:

```text
Use the `capacitor-plugins` skill from `cap-go/capacitor-skills` to install the `@capgo/capacitor-youtube-player` plugin in my project.
```

If you prefer Manual Setup, install the plugin by running the following commands and follow the platform-specific instructions below:

```bash
bun add @capgo/capacitor-youtube-player
bunx cap sync
```

Nothing else to install. To use inline feed players (`YoutubePlayerSurface`), turn on [Native Surface](#inline-feed-players-with-native-surface-mode-b-same-layer) in your Capacitor config.

## Native Implementation

### iOS

This plugin uses native **WKWebView** for iOS playback, which provides:

- **Fullscreen-only playback mode** for immersive viewing experience
- Direct YouTube iframe API integration
- Support for all YouTube iframe API parameters
- Native iOS modal presentation
- Cookie support for authentication via WKWebView's HTTPCookieStore
- **No external dependencies** - pure iOS SDK

**Important:** iOS always plays videos in fullscreen mode for the best user experience.

### Android

This plugin uses [android-youtube-player](https://github.com/PierfrancescoSoffritti/android-youtube-player) for native Android playback, which provides:

- **Modern, actively maintained library**
- Fullscreen support with immersive mode
- Direct YouTube iframe API integration
- Lifecycle-aware components
- Cookie support via CookieManager
- **No API key required**

> Seeing `com.google.android.youtube.player` build errors? Upgrade to `@capgo/capacitor-youtube-player` **v8.2.0+** and run `npx cap sync android`. The plugin now uses the `android-youtube-player` library instead of the deprecated YouTube Android Player API.

**Note:** Uses YouTube's iframe API internally, providing a consistent experience across platforms.

## Inline feed players with Native Surface (Mode B same-layer)

To embed inline YouTube players that scroll naturally inside DOM feeds while remaining compliant with the YouTube IFrame Player API Terms of Service, use `YoutubePlayerSurface`. It mounts a genuine native `WKWebView` (iOS) / Android `WebView` hosting the YouTube IFrame Player API through `@capgo/capacitor-native-surface` **Mode B** (`viewType: 'youtube-player'`, `placement: 'same-layer'` by default).

Turn it on in your Capacitor config, then sync. Nothing else to install or edit: the sync hook adds the native code on iOS and Android. Apps that only use fullscreen or overlay players leave it off and ship no extra code.

```ts
import type { CapacitorConfig } from '@capacitor/cli';
import type { YoutubePlayerConfig } from '@capgo/capacitor-youtube-player';

const config: CapacitorConfig = {
  plugins: {
    YoutubePlayer: {
      nativeSurface: true,
    } satisfies YoutubePlayerConfig,
  },
};

export default config;
```

```sh
bunx cap sync
```

With CocoaPods, the sync hook cannot edit your Podfile, so also add these lines to your app target in `ios/App/Podfile`, then run `bunx cap sync ios` again (Swift Package Manager and Android need nothing more):

```ruby
pod 'CapgoCapacitorNativeSurface', :path => '../../node_modules/@capgo/capacitor-native-surface'
pod 'CapgoCapacitorYoutubePlayer/NativeSurface', :path => '../../node_modules/@capgo/capacitor-youtube-player'
```

Upgrading from a setup that installed `@capgo/capacitor-native-surface` in your app: set `nativeSurface: true` before you sync (Swift Package Manager builds leave Native Surface out without it), and remove `@capgo/capacitor-native-surface` from your app's `package.json` or update it to 9.1.0 or later.

> **Stacking:** on iOS, `same-layer` places the player inside the scroll container, so DOM headers and modals can cover it. On Android, native-surface 9.0.0 resolves `same-layer` to a clipped overlay **above** the app WebView, so sticky headers and dialogs do not automatically cover the player. Call `setVisible(false)` when you open a modal and `setVisible(true)` when you close it.

```typescript
import { YoutubePlayer, YoutubePlayerSurface } from '@capgo/capacitor-youtube-player';

const feedScroll = document.querySelector<HTMLElement>('.feed-scroll');
const slotEl = document.querySelector<HTMLElement>('.video-slot')!;

const playerSurface = new YoutubePlayerSurface(slotEl, {
  videoId: 'dQw4w9WgXcQ',
  autoplay: false,
  controls: true,
  loop: false,
  mute: false,
  startSeconds: 0,
  scrollContainer: feedScroll,
});

// Listen to standard player events filtered by surfaceId
const listener = await YoutubePlayer.addListener('playerStateChange', (event) => {
  if (event.playerId === playerSurface.surfaceId) {
    console.log('Player state:', event.state);
  }
});

// Mounts a real native YouTube WebView inside the scroll container (`same-layer` on iOS, clipped overlay on Android)
await playerSurface.mount();

// Manually hide the player while a modal is open (needed on Android), without destroying playback state
await playerSurface.setVisible(false);
await playerSurface.setVisible(true);

// Force geometry sync after manual DOM layout changes
await playerSurface.syncGeometry();

// Clean up when the feed item unmounts
await playerSurface.unmount();
await listener.remove();
```

## Privacy & GDPR Compliance

This plugin now supports **privacy-enhanced mode** for better GDPR compliance. When enabled, the plugin uses `youtube-nocookie.com` domain instead of `youtube.com`, which prevents YouTube from storing visitor information until they actually play the video.

### Usage with Privacy-Enhanced Mode

```typescript
import { YoutubePlayer } from '@capgo/capacitor-youtube-player';

await YoutubePlayer.initialize({
  playerId: 'my-player',
  videoId: 'dQw4w9WgXcQ',
  playerSize: { width: 640, height: 360 },
  privacyEnhanced: true, // Enable privacy-enhanced mode
});
```

**Important Platform Notes:**

- **Web**: The `privacyEnhanced` option uses `youtube-nocookie.com` domain for better privacy
- **iOS**: Uses native WKWebView for fullscreen-only playback with YouTube iframe API
- **Android**: Uses android-youtube-player library with YouTube iframe API

**For full GDPR compliance, you should also:**

- Display a cookie consent banner before loading videos
- Update your privacy policy to disclose YouTube's data collection
- Consider implementing a "click to load" placeholder for videos

## Cookie Support (Preventing Bot Detection)

The plugin now supports passing cookies to the YouTube player to help prevent the "sign in to confirm you're not a bot" message that YouTube sometimes displays.

### Usage with Cookies

```typescript
import { YoutubePlayer } from '@capgo/capacitor-youtube-player';

await YoutubePlayer.initialize({
  playerId: 'my-player',
  videoId: 'dQw4w9WgXcQ',
  playerSize: { width: 640, height: 360 },
  cookies: 'CONSENT=YES+cb; VISITOR_INFO1_LIVE=xyz123', // Your YouTube cookies
});
```

**Platform Support:**

- **Web**: ✅ Cookies are set via `document.cookie` with `SameSite=None; Secure` attributes
- **iOS**: ✅ Cookies are set in WKWebView's HTTPCookieStore for the `.youtube.com` domain (native WKWebView, fullscreen-only mode)
- **Android**: ✅ Cookies are set via CookieManager in the WebView for YouTube domains

**Important Notes:**

- **Cookie Format**: Pass cookies as a semicolon-separated string (e.g., `"name1=value1; name2=value2"`)
- **Getting Cookies**: You can obtain valid YouTube cookies from your browser's developer tools when signed into YouTube
- **Security**: All cookies are automatically set with secure attributes (HTTPS only)
- **Domain**: Cookies are set for `.youtube.com` to work across all YouTube subdomains
- **Android**: Uses android-youtube-player library which is based on YouTube's iframe API, so cookies work similarly to the web platform

**Common YouTube Cookies:**

- `CONSENT`: YouTube consent cookie (helps with GDPR compliance)
- `VISITOR_INFO1_LIVE`: Visitor tracking cookie
- `YSC`: YouTube session cookie
- `PREF`: User preferences cookie

## Fix YouTube Error 152/153 in the Plugin WKWebView (iOS)

The native fullscreen player uses its own `WKWebView`. On recent iOS versions, that WebView must send a valid HTTP `Referer` header when loading YouTube embed resources.

The plugin loads its internal player page with a real https base URL (`https://localhost` by default) and the plain `https://www.youtube.com` embed iframe, so the iframe sends that origin as its `Referer` and the IFrame API handshake uses the same origin. Configure the origin with:

```json
{
  "plugins": {
    "YoutubePlayer": {
      "refererHeader": "https://localhost"
    }
  }
}
```

`refererHeader` defaults to `https://localhost` when omitted. Use your own public https origin if you prefer. For the native iOS player only the origin (scheme, host and port) of the value is used. Do not use a `youtube.com` Referer: YouTube answers it with `Error code: 152 - 4` (a missing Referer gives error 153). This is separate from `patchRefererHeader`, which only patches Capacitor's main WebView during `cap sync`.

Error 153 with `patchRefererHeader: true` usually means the main WebView patch never ran (the native iOS player does not depend on it). The config block alone does nothing without `@capgo/capacitor-youtube-player` in app dependencies and a successful `npx cap sync`.

## Fix YouTube Referer Blocking in the Main WebView

If YouTube works inside the plugin but breaks when the same app loads YouTube pages, embeds, or APIs through Capacitor's main WebView, this plugin can ship the fix for you.

Install `@capgo/capacitor-youtube-player` in app `dependencies` (not only `capacitor.config.ts`). Capacitor runs this plugin's `capacitor:sync:before` hook during `npx cap sync` / `npx cap update`. That hook is not an npm `postinstall` script, so npm `allowScripts` does not control it.

When enabled, `@capgo/capacitor-youtube-player` patches Capacitor during `cap sync` / `cap update` and makes intercepted YouTube requests look like a real browser request by adding a valid `Referer` header.

Why this is useful:
- No `patch-package` maintenance in your app.
- Opt-in only: nothing changes until you enable it.
- Scoped safely: only YouTube hosts are affected.
- Existing request-level `Referer` headers still win.
- Works on both iOS and Android for Capacitor `9.x`.

Enable it in your Capacitor config:

```json
{
  "plugins": {
    "YoutubePlayer": {
      "patchRefererHeader": true,
      "refererHeader": "https://localhost"
    }
  }
}
```

What happens when it is enabled:
- The plugin hooks into Capacitor sync/update and patches the installed `@capacitor/ios` and `@capacitor/android` packages in `node_modules`.
- YouTube-related hosts are touched, including `youtube.com`, `youtube-nocookie.com`, `youtu.be`, `googlevideo.com`, `ytimg.com`, and `gstatic.com`.
- Requests that already define any `Referer` header keep their original value.
- `refererHeader` is optional and defaults to `https://localhost`.
- If the installed `@capacitor/ios` or `@capacitor/android` native code is not the shape the patch expects, that platform is skipped with a `[YoutubePlayer] Skipped the Capacitor <platform> Referer patch` message and its files are left unchanged: every file of the platform is checked in memory before anything is written, so an unrecognized file never leaves that platform half patched. This guarantee covers unrecognized code only. If writing a file fails (for example a read-only `node_modules` or a full disk), sync fails with an error and files written before the failure stay patched, because writes are sequential and are not rolled back. Each file is written atomically (to a temporary file that then replaces the original), so a failed write never leaves a partially written file such as `WebViewAssetHandler.swift`. Fix the cause (permissions, disk space) and run `npx cap sync` again: the patch is idempotent and completes the remaining files. If a file was truncated by an earlier plugin release that did not write atomically, reinstall the affected platform package before syncing again, as described below. Existing content is kept as it is, including a broken patch from an earlier plugin release (such as the `request.url` call), so a skipped platform can still fail to build. If the files were modified locally (for example by an earlier plugin release), reinstall the package of the skipped platform and sync again: `rm -rf node_modules/@capacitor/ios && npm install` for iOS, or `rm -rf node_modules/@capacitor/android && npm install` for Android. Reinstalling does not help when the installed Capacitor 9.x release itself has a source shape the patch does not recognize; if the skip message remains after a reinstall, open an issue with the Capacitor version and the sync output. A skipped platform does not fail `npx cap sync`; the message is the only signal, and other platforms are still patched.
- `npx cap sync` fails with an error message that starts with `[YoutubePlayer]` when the Capacitor version is unsupported, no Capacitor native package is installed, or a platform that was patched still lacks the patch afterwards.
- Apps that synced with plugin 9.0.0 on Capacitor 9 and hit `Value of type 'CapacitorUrlRequest' has no member 'url'` update the plugin and run `npx cap sync ios` again: the patch repairs the generated call in place. If sync instead reports that iOS was skipped, reinstall `@capacitor/ios` as described above and sync again, and report the skip if it remains.

Verify after sync (optional):

From an app install, confirm the patch marker is present. Run only the commands for native platforms you actually have installed:

iOS:

```bash
grep -R CAPGO_YOUTUBE_REFERER_PATCH node_modules/@capacitor/ios/Sources
grep googlevideo.com node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift
```

Android:

```bash
grep -R CAPGO_YOUTUBE_REFERER_PATCH node_modules/@capacitor/android/capacitor/src/main/java
grep googlevideo.com node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java
```

From a plugin repository checkout, run the patch unit tests:

```bash
bun run test:patch
```

With iOS SPM, Capacitor still resolves `node_modules/@capacitor/ios`, so a successful patch in `node_modules` applies to SPM builds as well.

Good defaults:
- Turn on `patchRefererHeader` if your app loads YouTube content in the main Capacitor WebView.
- Leave `refererHeader` alone unless your integration needs a different valid `http` or `https` origin.

Compatibility:
- Supported on Capacitor `9.x`.
- The patch is applied only for installed native platforms, so iOS-only and Android-only apps are both supported.

## API

<docgen-index>

* [`initialize(...)`](#initialize)
* [`createPlayer(...)`](#createplayer)
* [`setPlayerFrame(...)`](#setplayerframe)
* [`destroy(...)`](#destroy)
* [`stopVideo(...)`](#stopvideo)
* [`playVideo(...)`](#playvideo)
* [`pauseVideo(...)`](#pausevideo)
* [`seekTo(...)`](#seekto)
* [`loadVideoById(...)`](#loadvideobyid)
* [`cueVideoById(...)`](#cuevideobyid)
* [`loadVideoByUrl(...)`](#loadvideobyurl)
* [`cueVideoByUrl(...)`](#cuevideobyurl)
* [`cuePlaylist(...)`](#cueplaylist)
* [`loadPlaylist(...)`](#loadplaylist)
* [`nextVideo(...)`](#nextvideo)
* [`previousVideo(...)`](#previousvideo)
* [`playVideoAt(...)`](#playvideoat)
* [`mute(...)`](#mute)
* [`unMute(...)`](#unmute)
* [`isMuted(...)`](#ismuted)
* [`setVolume(...)`](#setvolume)
* [`getVolume(...)`](#getvolume)
* [`setSize(...)`](#setsize)
* [`getPlaybackRate(...)`](#getplaybackrate)
* [`setPlaybackRate(...)`](#setplaybackrate)
* [`getAvailablePlaybackRates(...)`](#getavailableplaybackrates)
* [`setLoop(...)`](#setloop)
* [`setShuffle(...)`](#setshuffle)
* [`getVideoLoadedFraction(...)`](#getvideoloadedfraction)
* [`getPlayerState(...)`](#getplayerstate)
* [`getAllPlayersEventsState()`](#getallplayerseventsstate)
* [`getCurrentTime(...)`](#getcurrenttime)
* [`toggleFullScreen(...)`](#togglefullscreen)
* [`getPlaybackQuality(...)`](#getplaybackquality)
* [`setPlaybackQuality(...)`](#setplaybackquality)
* [`getAvailableQualityLevels(...)`](#getavailablequalitylevels)
* [`getDuration(...)`](#getduration)
* [`getVideoUrl(...)`](#getvideourl)
* [`getVideoEmbedCode(...)`](#getvideoembedcode)
* [`getPlaylist(...)`](#getplaylist)
* [`getPlaylistIndex(...)`](#getplaylistindex)
* [`getIframe(...)`](#getiframe)
* [`addEventListener(...)`](#addeventlistener)
* [`removeEventListener(...)`](#removeeventlistener)
* [`addListener(E, ...)`](#addlistenere-)
* [`removeAllListeners()`](#removealllisteners)
* [`getPluginVersion()`](#getpluginversion)
* [Interfaces](#interfaces)
* [Type Aliases](#type-aliases)
* [Enums](#enums)

</docgen-index>

<docgen-api>
<!--Update the source file JSDoc comments and rerun docgen to update the docs below-->

YouTube Player Plugin interface for Capacitor.
Provides methods to control YouTube video playback in your app.

### initialize(...)

```typescript
initialize(options: IPlayerOptions) => Promise<{ playerReady: boolean; player: string; } | undefined>
```

Initialize a new YouTube player instance.

| Param         | Type                                                      | Description                            |
| ------------- | --------------------------------------------------------- | -------------------------------------- |
| **`options`** | <code><a href="#iplayeroptions">IPlayerOptions</a></code> | - Configuration options for the player |

**Returns:** <code>Promise&lt;{ playerReady: boolean; player: string; }&gt;</code>

--------------------


### createPlayer(...)

```typescript
createPlayer(options: CreatePlayerOptions) => Promise<{ playerReady: boolean; player: string; } | undefined>
```

Convenience alias for `initialize` with a viewport frame and video id.
Creates an inline native overlay player (Android/iOS) or mounts into the DOM on web.

| Param         | Type                                                                |
| ------------- | ------------------------------------------------------------------- |
| **`options`** | <code><a href="#createplayeroptions">CreatePlayerOptions</a></code> |

**Returns:** <code>Promise&lt;{ playerReady: boolean; player: string; }&gt;</code>

--------------------


### setPlayerFrame(...)

```typescript
setPlayerFrame(options: SetPlayerFrameOptions) => Promise<{ result: { method: string; value: IPlayerFrame; }; }>
```

Update the viewport frame of a native inline player.
Call on scroll, resize, and orientation changes to keep the overlay aligned with your layout.

| Param         | Type                                                                    |
| ------------- | ----------------------------------------------------------------------- |
| **`options`** | <code><a href="#setplayerframeoptions">SetPlayerFrameOptions</a></code> |

**Returns:** <code>Promise&lt;{ result: { method: string; value: <a href="#iplayerframe">IPlayerFrame</a>; }; }&gt;</code>

--------------------


### destroy(...)

```typescript
destroy(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Destroy a player instance and free resources.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### stopVideo(...)

```typescript
stopVideo(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Stop video playback and cancel loading.
Use this sparingly - pauseVideo() is usually preferred.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### playVideo(...)

```typescript
playVideo(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Play the currently cued or loaded video.
Final player state will be PLAYING (1).

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### pauseVideo(...)

```typescript
pauseVideo(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Pause the currently playing video.
Final player state will be PAUSED (2), unless already ENDED (0).

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### seekTo(...)

```typescript
seekTo(options: SeekToOptions) => Promise<{ result: { method: string; value: boolean; seconds: number; allowSeekAhead: boolean; }; }>
```

Seek to a specific time in the video.
If player is paused, it remains paused. If playing, continues playing.

| Param         | Type                                                    | Description           |
| ------------- | ------------------------------------------------------- | --------------------- |
| **`options`** | <code><a href="#seektooptions">SeekToOptions</a></code> | - Player seek options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; seconds: number; allowSeekAhead: boolean; }; }&gt;</code>

--------------------


### loadVideoById(...)

```typescript
loadVideoById(options: VideoByIdMethodOptions) => Promise<{ result: { method: string; value: boolean; options: IVideoOptionsById; }; }>
```

Load and play a video by its YouTube ID.

| Param         | Type                                                                      | Description                                             |
| ------------- | ------------------------------------------------------------------------- | ------------------------------------------------------- |
| **`options`** | <code><a href="#videobyidmethodoptions">VideoByIdMethodOptions</a></code> | - Video loading options (ID, start time, quality, etc.) |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; options: <a href="#ivideooptionsbyid">IVideoOptionsById</a>; }; }&gt;</code>

--------------------


### cueVideoById(...)

```typescript
cueVideoById(options: VideoByIdMethodOptions) => Promise<{ result: { method: string; value: boolean; options: IVideoOptionsById; }; }>
```

Cue a video by ID without playing it.
Loads thumbnail and prepares player, but doesn't request video until playVideo() called.

| Param         | Type                                                                      | Description                                           |
| ------------- | ------------------------------------------------------------------------- | ----------------------------------------------------- |
| **`options`** | <code><a href="#videobyidmethodoptions">VideoByIdMethodOptions</a></code> | - Video cuing options (ID, start time, quality, etc.) |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; options: <a href="#ivideooptionsbyid">IVideoOptionsById</a>; }; }&gt;</code>

--------------------


### loadVideoByUrl(...)

```typescript
loadVideoByUrl(options: VideoByUrlMethodOptions) => Promise<{ result: { method: string; value: boolean; options: IVideoOptionsByUrl; }; }>
```

Load and play a video by its full URL.

| Param         | Type                                                                        | Description                                 |
| ------------- | --------------------------------------------------------------------------- | ------------------------------------------- |
| **`options`** | <code><a href="#videobyurlmethodoptions">VideoByUrlMethodOptions</a></code> | - Video loading options including media URL |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; options: <a href="#ivideooptionsbyurl">IVideoOptionsByUrl</a>; }; }&gt;</code>

--------------------


### cueVideoByUrl(...)

```typescript
cueVideoByUrl(options: VideoByUrlMethodOptions) => Promise<{ result: { method: string; value: boolean; options: IVideoOptionsByUrl; }; }>
```

Cue a video by URL without playing it.

| Param         | Type                                                                        | Description                               |
| ------------- | --------------------------------------------------------------------------- | ----------------------------------------- |
| **`options`** | <code><a href="#videobyurlmethodoptions">VideoByUrlMethodOptions</a></code> | - Video cuing options including media URL |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; options: <a href="#ivideooptionsbyurl">IVideoOptionsByUrl</a>; }; }&gt;</code>

--------------------


### cuePlaylist(...)

```typescript
cuePlaylist(options: PlaylistMethodOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Cue a playlist without playing it.
Loads playlist and prepares first video.

| Param         | Type                                                                    |
| ------------- | ----------------------------------------------------------------------- |
| **`options`** | <code><a href="#playlistmethodoptions">PlaylistMethodOptions</a></code> |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### loadPlaylist(...)

```typescript
loadPlaylist(options: PlaylistMethodOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Load and play a playlist.

| Param         | Type                                                                    |
| ------------- | ----------------------------------------------------------------------- |
| **`options`** | <code><a href="#playlistmethodoptions">PlaylistMethodOptions</a></code> |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### nextVideo(...)

```typescript
nextVideo(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Play the next video in the playlist.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### previousVideo(...)

```typescript
previousVideo(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Play the previous video in the playlist.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### playVideoAt(...)

```typescript
playVideoAt(options: PlayVideoAtOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Play a specific video in the playlist by index.

| Param         | Type                                                              | Description                          |
| ------------- | ----------------------------------------------------------------- | ------------------------------------ |
| **`options`** | <code><a href="#playvideoatoptions">PlayVideoAtOptions</a></code> | - Player playlist navigation options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### mute(...)

```typescript
mute(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Mute the player audio.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### unMute(...)

```typescript
unMute(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Unmute the player audio.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### isMuted(...)

```typescript
isMuted(options: PlayerIdOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Check if the player is currently muted.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### setVolume(...)

```typescript
setVolume(options: SetVolumeOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Set the player volume level.

| Param         | Type                                                          | Description             |
| ------------- | ------------------------------------------------------------- | ----------------------- |
| **`options`** | <code><a href="#setvolumeoptions">SetVolumeOptions</a></code> | - Player volume options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### getVolume(...)

```typescript
getVolume(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the current player volume level.
Returns volume even if player is muted.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### setSize(...)

```typescript
setSize(options: SetSizeOptions) => Promise<{ result: { method: string; value: { width: number; height: number; }; }; }>
```

Set the player dimensions in pixels.

| Param         | Type                                                      | Description           |
| ------------- | --------------------------------------------------------- | --------------------- |
| **`options`** | <code><a href="#setsizeoptions">SetSizeOptions</a></code> | - Player size options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: { width: number; height: number; }; }; }&gt;</code>

--------------------


### getPlaybackRate(...)

```typescript
getPlaybackRate(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the current playback rate.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### setPlaybackRate(...)

```typescript
setPlaybackRate(options: SetPlaybackRateOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Set the playback speed.

| Param         | Type                                                                      | Description             |
| ------------- | ------------------------------------------------------------------------- | ----------------------- |
| **`options`** | <code><a href="#setplaybackrateoptions">SetPlaybackRateOptions</a></code> | - Playback rate options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### getAvailablePlaybackRates(...)

```typescript
getAvailablePlaybackRates(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number[]; }; }>
```

Get list of available playback rates for current video.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number[]; }; }&gt;</code>

--------------------


### setLoop(...)

```typescript
setLoop(options: SetLoopOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Enable or disable playlist looping.
When enabled, playlist will restart from beginning after last video.

| Param         | Type                                                      | Description             |
| ------------- | --------------------------------------------------------- | ----------------------- |
| **`options`** | <code><a href="#setloopoptions">SetLoopOptions</a></code> | - Playlist loop options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### setShuffle(...)

```typescript
setShuffle(options: SetShuffleOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Enable or disable playlist shuffle.

| Param         | Type                                                            | Description                |
| ------------- | --------------------------------------------------------------- | -------------------------- |
| **`options`** | <code><a href="#setshuffleoptions">SetShuffleOptions</a></code> | - Playlist shuffle options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### getVideoLoadedFraction(...)

```typescript
getVideoLoadedFraction(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the fraction of the video that has been buffered.
More reliable than deprecated getVideoBytesLoaded/getVideoBytesTotal.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### getPlayerState(...)

```typescript
getPlayerState(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the current state of the player.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### getAllPlayersEventsState()

```typescript
getAllPlayersEventsState() => Promise<{ result: { method: string; value: Map<string, IPlayerState>; }; }>
```

Get event states for all active players.
Useful for tracking multiple player instances.

**Returns:** <code>Promise&lt;{ result: { method: string; value: <a href="#map">Map</a>&lt;string, <a href="#iplayerstate">IPlayerState</a>&gt;; }; }&gt;</code>

--------------------


### getCurrentTime(...)

```typescript
getCurrentTime(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the current playback position in seconds.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### toggleFullScreen(...)

```typescript
toggleFullScreen(options: ToggleFullScreenOptions) => Promise<{ result: { method: string; value: boolean | null | undefined; }; }>
```

Toggle fullscreen mode on or off.

| Param         | Type                                                                        | Description          |
| ------------- | --------------------------------------------------------------------------- | -------------------- |
| **`options`** | <code><a href="#togglefullscreenoptions">ToggleFullScreenOptions</a></code> | - Fullscreen options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean | null; }; }&gt;</code>

--------------------


### getPlaybackQuality(...)

```typescript
getPlaybackQuality(options: PlayerIdOptions) => Promise<{ result: { method: string; value: IPlaybackQuality; }; }>
```

Get the current playback quality.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: <a href="#iplaybackquality">IPlaybackQuality</a>; }; }&gt;</code>

--------------------


### setPlaybackQuality(...)

```typescript
setPlaybackQuality(options: SetPlaybackQualityOptions) => Promise<{ result: { method: string; value: boolean; }; }>
```

Set the suggested playback quality.
Actual quality may differ based on network conditions.

| Param         | Type                                                                            | Description                |
| ------------- | ------------------------------------------------------------------------------- | -------------------------- |
| **`options`** | <code><a href="#setplaybackqualityoptions">SetPlaybackQualityOptions</a></code> | - Playback quality options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: boolean; }; }&gt;</code>

--------------------


### getAvailableQualityLevels(...)

```typescript
getAvailableQualityLevels(options: PlayerIdOptions) => Promise<{ result: { method: string; value: IPlaybackQuality[]; }; }>
```

Get list of available quality levels for current video.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: IPlaybackQuality[]; }; }&gt;</code>

--------------------


### getDuration(...)

```typescript
getDuration(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the duration of the current video in seconds.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### getVideoUrl(...)

```typescript
getVideoUrl(options: PlayerIdOptions) => Promise<{ result: { method: string; value: string; }; }>
```

Get the YouTube.com URL for the current video.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: string; }; }&gt;</code>

--------------------


### getVideoEmbedCode(...)

```typescript
getVideoEmbedCode(options: PlayerIdOptions) => Promise<{ result: { method: string; value: string; }; }>
```

Get the embed code for the current video.
Returns HTML iframe embed code.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: string; }; }&gt;</code>

--------------------


### getPlaylist(...)

```typescript
getPlaylist(options: PlayerIdOptions) => Promise<{ result: { method: string; value: string[]; }; }>
```

Get array of video IDs in the current playlist.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: string[]; }; }&gt;</code>

--------------------


### getPlaylistIndex(...)

```typescript
getPlaylistIndex(options: PlayerIdOptions) => Promise<{ result: { method: string; value: number; }; }>
```

Get the index of the currently playing video in the playlist.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: number; }; }&gt;</code>

--------------------


### getIframe(...)

```typescript
getIframe(options: PlayerIdOptions) => Promise<{ result: { method: string; value: HTMLIFrameElement; }; }>
```

Get the iframe DOM element for the player.
Web platform only.

| Param         | Type                                                        | Description               |
| ------------- | ----------------------------------------------------------- | ------------------------- |
| **`options`** | <code><a href="#playeridoptions">PlayerIdOptions</a></code> | - Player instance options |

**Returns:** <code>Promise&lt;{ result: { method: string; value: any; }; }&gt;</code>

--------------------


### addEventListener(...)

```typescript
addEventListener<TEvent extends PlayerEvent>(options: PlayerEventListenerOptions<TEvent>) => void
```

Add an event listener to the player.
Web platform only.

| Param         | Type                                                                                            | Description              |
| ------------- | ----------------------------------------------------------------------------------------------- | ------------------------ |
| **`options`** | <code><a href="#playereventlisteneroptions">PlayerEventListenerOptions</a>&lt;TEvent&gt;</code> | - Event listener options |

--------------------


### removeEventListener(...)

```typescript
removeEventListener<TEvent extends PlayerEvent>(options: PlayerEventListenerOptions<TEvent>) => void
```

Remove an event listener from the player.
Web platform only.

| Param         | Type                                                                                            | Description              |
| ------------- | ----------------------------------------------------------------------------------------------- | ------------------------ |
| **`options`** | <code><a href="#playereventlisteneroptions">PlayerEventListenerOptions</a>&lt;TEvent&gt;</code> | - Event listener options |

--------------------


### addListener(E, ...)

```typescript
addListener<E extends YoutubePlayerEventName>(eventName: E, listenerFunc: (event: YoutubePlayerListenerEventMap[E]) => void) => Promise<PluginListenerHandle>
```

Listen for player events on Android, iOS, and Web.
Events: `playerReady`, `playerStateChange`, `playerError`, `currentTimeChange`,
`playbackRateChange`, `fullscreenChange`.

| Param              | Type                                                              |
| ------------------ | ----------------------------------------------------------------- |
| **`eventName`**    | <code>E</code>                                                    |
| **`listenerFunc`** | <code>(event: YoutubePlayerListenerEventMap[E]) =&gt; void</code> |

**Returns:** <code>Promise&lt;<a href="#pluginlistenerhandle">PluginListenerHandle</a>&gt;</code>

--------------------


### removeAllListeners()

```typescript
removeAllListeners() => Promise<void>
```

Remove all listeners for this plugin.

--------------------


### getPluginVersion()

```typescript
getPluginVersion() => Promise<{ version: string; }>
```

Get the plugin version number.
Returns platform-specific version information.

**Returns:** <code>Promise&lt;{ version: string; }&gt;</code>

--------------------


### Interfaces


#### IPlayerOptions

Configuration options for initializing a YouTube player instance.
All size and playback settings are configured through this interface.

| Prop                  | Type                                                  | Description                                                                                                                                                                                                                                                                                                                                                                                                                       | Default                |
| --------------------- | ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- |
| **`playerId`**        | <code>string</code>                                   | Unique identifier for the player instance. Used to reference this player in API calls.                                                                                                                                                                                                                                                                                                                                            |                        |
| **`elementId`**       | <code>string</code>                                   | DOM element id used to mount the player on web. Falls back to `playerId` when omitted.                                                                                                                                                                                                                                                                                                                                            |                        |
| **`playerSize`**      | <code><a href="#iplayersize">IPlayerSize</a></code>   | Dimensions of the player in pixels.                                                                                                                                                                                                                                                                                                                                                                                               |                        |
| **`playerFrame`**     | <code><a href="#iplayerframe">IPlayerFrame</a></code> | Viewport frame for native inline overlay players (Android/iOS). When set, `x`/`y` position the native view; `width`/`height` must be at least 200 CSS pixels.                                                                                                                                                                                                                                                                     |                        |
| **`videoId`**         | <code>string</code>                                   | YouTube video ID to load.                                                                                                                                                                                                                                                                                                                                                                                                         |                        |
| **`fullscreen`**      | <code>boolean</code>                                  | Whether to start the video in fullscreen mode.                                                                                                                                                                                                                                                                                                                                                                                    | <code>false</code>     |
| **`playerVars`**      | <code><a href="#iplayervars">IPlayerVars</a></code>   | YouTube player parameters to customize playback behavior. See: https://developers.google.com/youtube/player_parameters                                                                                                                                                                                                                                                                                                            |                        |
| **`debug`**           | <code>boolean</code>                                  | Enable debug logging for troubleshooting.                                                                                                                                                                                                                                                                                                                                                                                         | <code>false</code>     |
| **`privacyEnhanced`** | <code>boolean</code>                                  | Use privacy-enhanced mode (youtube-nocookie.com) for better GDPR compliance. When enabled, YouTube won't store information about visitors on your website unless they play the video. **Note:** Only applies to web platform. Native platforms use different APIs.                                                                                                                                                                | <code>false</code>     |
| **`cookies`**         | <code>string</code>                                   | Cookies to be set for the YouTube player. This can help bypass the "sign in to confirm you're not a bot" message. Pass cookies as a semicolon-separated string (e.g., "name1=value1; name2=value2"). **Platform Support:** - Web: Sets cookies via document.cookie - iOS: Sets cookies in WKWebView's HTTPCookieStore - Android: Sets cookies via CookieManager (note: native YouTube Player API has separate session management) | <code>undefined</code> |


#### IPlayerSize

Player dimensions in pixels.

| Prop         | Type                | Description      |
| ------------ | ------------------- | ---------------- |
| **`height`** | <code>number</code> | Height in pixels |
| **`width`**  | <code>number</code> | Width in pixels  |


#### IPlayerFrame

Viewport-relative frame for native inline players (CSS pixels).
The native view is positioned above the WebView and should be kept in sync on scroll/resize.

| Prop         | Type                | Description                                     |
| ------------ | ------------------- | ----------------------------------------------- |
| **`x`**      | <code>number</code> | X offset from the viewport origin in CSS pixels |
| **`y`**      | <code>number</code> | Y offset from the viewport origin in CSS pixels |
| **`width`**  | <code>number</code> | Width in CSS pixels (minimum 200)               |
| **`height`** | <code>number</code> | Height in CSS pixels (minimum 200)              |


#### IPlayerVars

YouTube player parameters for customizing player behavior and appearance.

| Prop                 | Type                | Description                                                            |
| -------------------- | ------------------- | ---------------------------------------------------------------------- |
| **`autoplay`**       | <code>number</code> | Whether to autoplay the video (0 = no, 1 = yes)                        |
| **`cc_load_policy`** | <code>number</code> | Force closed captions to show by default (1 = show)                    |
| **`color`**          | <code>string</code> | Player controls color ('red' or 'white')                               |
| **`controls`**       | <code>number</code> | Whether to show player controls (0 = hide, 1 = show, 2 = show on load) |
| **`disablekb`**      | <code>number</code> | Disable keyboard controls (0 = enable, 1 = disable)                    |
| **`enablejsapi`**    | <code>number</code> | Enable JavaScript API (1 = enable)                                     |
| **`end`**            | <code>number</code> | Time in seconds to stop playback                                       |
| **`fs`**             | <code>number</code> | Show fullscreen button (0 = hide, 1 = show)                            |
| **`hl`**             | <code>string</code> | Player interface language (ISO 639-1 code)                             |
| **`iv_load_policy`** | <code>number</code> | Show video annotations (1 = show, 3 = hide)                            |
| **`list`**           | <code>string</code> | Playlist or content ID to load                                         |
| **`listType`**       | <code>string</code> | Type of content in 'list' parameter                                    |
| **`loop`**           | <code>number</code> | Loop the video (0 = no, 1 = yes, requires playlist)                    |
| **`modestbranding`** | <code>number</code> | Hide YouTube logo (0 = show, 1 = hide)                                 |
| **`origin`**         | <code>string</code> | Domain origin for extra security                                       |
| **`playlist`**       | <code>string</code> | Comma-separated list of video IDs to play                              |
| **`playsinline`**    | <code>number</code> | Play inline on iOS (0 = fullscreen, 1 = inline)                        |
| **`rel`**            | <code>number</code> | Show related videos (0 = from same channel, 1 = any)                   |
| **`showinfo`**       | <code>number</code> | Show video information (deprecated, always hidden)                     |
| **`start`**          | <code>number</code> | Time in seconds to start playback                                      |


#### CreatePlayerOptions

Convenience options for `createPlayer` (frame + video + player options).

| Prop              | Type                                                  | Description                                                    |
| ----------------- | ----------------------------------------------------- | -------------------------------------------------------------- |
| **`playerId`**    | <code>string</code>                                   | Unique identifier for the player instance                      |
| **`videoId`**     | <code>string</code>                                   | YouTube video ID to load                                       |
| **`playerSize`**  | <code><a href="#iplayersize">IPlayerSize</a></code>   | Dimensions of the player in pixels                             |
| **`playerFrame`** | <code><a href="#iplayerframe">IPlayerFrame</a></code> | Viewport frame for native inline overlay players (Android/iOS) |


#### SetPlayerFrameOptions

| Prop           | Type                | Description                                     |
| -------------- | ------------------- | ----------------------------------------------- |
| **`playerId`** | <code>string</code> | Unique identifier for the player instance       |
| **`x`**        | <code>number</code> | X offset from the viewport origin in CSS pixels |
| **`y`**        | <code>number</code> | Y offset from the viewport origin in CSS pixels |
| **`width`**    | <code>number</code> | Width in CSS pixels (minimum 200)               |
| **`height`**   | <code>number</code> | Height in CSS pixels (minimum 200)              |


#### PlayerIdOptions

| Prop           | Type                | Description                               |
| -------------- | ------------------- | ----------------------------------------- |
| **`playerId`** | <code>string</code> | Unique identifier for the player instance |


#### SeekToOptions

| Prop                 | Type                 | Description                               |
| -------------------- | -------------------- | ----------------------------------------- |
| **`playerId`**       | <code>string</code>  | Unique identifier for the player instance |
| **`seconds`**        | <code>number</code>  |                                           |
| **`allowSeekAhead`** | <code>boolean</code> |                                           |


#### IVideoOptionsById

Options for loading a video by its YouTube ID.

| Prop          | Type                | Description      |
| ------------- | ------------------- | ---------------- |
| **`videoId`** | <code>string</code> | YouTube video ID |


#### VideoByIdMethodOptions

| Prop           | Type                                                            | Description                               |
| -------------- | --------------------------------------------------------------- | ----------------------------------------- |
| **`playerId`** | <code>string</code>                                             | Unique identifier for the player instance |
| **`options`**  | <code><a href="#ivideooptionsbyid">IVideoOptionsById</a></code> |                                           |


#### IVideoOptionsByUrl

Options for loading a video by its media URL.

| Prop                  | Type                | Description            |
| --------------------- | ------------------- | ---------------------- |
| **`mediaContentUrl`** | <code>string</code> | Full YouTube video URL |


#### VideoByUrlMethodOptions

| Prop           | Type                                                              | Description                               |
| -------------- | ----------------------------------------------------------------- | ----------------------------------------- |
| **`playerId`** | <code>string</code>                                               | Unique identifier for the player instance |
| **`options`**  | <code><a href="#ivideooptionsbyurl">IVideoOptionsByUrl</a></code> |                                           |


#### PlaylistMethodOptions

| Prop                  | Type                                                          | Description                               |
| --------------------- | ------------------------------------------------------------- | ----------------------------------------- |
| **`playerId`**        | <code>string</code>                                           | Unique identifier for the player instance |
| **`playlistOptions`** | <code><a href="#iplaylistoptions">IPlaylistOptions</a></code> |                                           |


#### IPlaylistOptions

Options for loading and playing YouTube playlists.

| Prop                   | Type                                                  | Description                                         |
| ---------------------- | ----------------------------------------------------- | --------------------------------------------------- |
| **`listType`**         | <code>'playlist' \| 'search' \| 'user_uploads'</code> | Type of playlist to load                            |
| **`list`**             | <code>string</code>                                   | Playlist ID or search query (depending on listType) |
| **`playlist`**         | <code>string[]</code>                                 | Array of video IDs to play as a playlist            |
| **`index`**            | <code>number</code>                                   | Index of the video to start with (0-based)          |
| **`startSeconds`**     | <code>number</code>                                   | Time in seconds to start the first video            |
| **`suggestedQuality`** | <code>string</code>                                   | Suggested playback quality                          |


#### PlayVideoAtOptions

| Prop           | Type                | Description                               |
| -------------- | ------------------- | ----------------------------------------- |
| **`playerId`** | <code>string</code> | Unique identifier for the player instance |
| **`index`**    | <code>number</code> |                                           |


#### SetVolumeOptions

| Prop           | Type                | Description                               |
| -------------- | ------------------- | ----------------------------------------- |
| **`playerId`** | <code>string</code> | Unique identifier for the player instance |
| **`volume`**   | <code>number</code> |                                           |


#### SetSizeOptions

| Prop           | Type                | Description                               |
| -------------- | ------------------- | ----------------------------------------- |
| **`playerId`** | <code>string</code> | Unique identifier for the player instance |
| **`width`**    | <code>number</code> |                                           |
| **`height`**   | <code>number</code> |                                           |


#### SetPlaybackRateOptions

| Prop                | Type                | Description                               |
| ------------------- | ------------------- | ----------------------------------------- |
| **`playerId`**      | <code>string</code> | Unique identifier for the player instance |
| **`suggestedRate`** | <code>number</code> |                                           |


#### SetLoopOptions

| Prop                | Type                 | Description                               |
| ------------------- | -------------------- | ----------------------------------------- |
| **`playerId`**      | <code>string</code>  | Unique identifier for the player instance |
| **`loopPlaylists`** | <code>boolean</code> |                                           |


#### SetShuffleOptions

| Prop                  | Type                 | Description                               |
| --------------------- | -------------------- | ----------------------------------------- |
| **`playerId`**        | <code>string</code>  | Unique identifier for the player instance |
| **`shufflePlaylist`** | <code>boolean</code> |                                           |


#### Map

| Prop       | Type                |
| ---------- | ------------------- |
| **`size`** | <code>number</code> |

| Method      | Signature                                                                                                      |
| ----------- | -------------------------------------------------------------------------------------------------------------- |
| **clear**   | () =&gt; void                                                                                                  |
| **delete**  | (key: K) =&gt; boolean                                                                                         |
| **forEach** | (callbackfn: (value: V, key: K, map: <a href="#map">Map</a>&lt;K, V&gt;) =&gt; void, thisArg?: any) =&gt; void |
| **get**     | (key: K) =&gt; V \| undefined                                                                                  |
| **has**     | (key: K) =&gt; boolean                                                                                         |
| **set**     | (key: K, value: V) =&gt; this                                                                                  |


#### IPlayerState

Internal state tracking for player events.
Used to monitor which events have been triggered.

| Prop         | Type                                                                                                               | Description                     |
| ------------ | ------------------------------------------------------------------------------------------------------------------ | ------------------------------- |
| **`events`** | <code>{ onReady?: unknown; onStateChange?: unknown; onPlaybackQualityChange?: unknown; onError?: unknown; }</code> | Event handlers and their states |


#### ToggleFullScreenOptions

| Prop               | Type                         | Description                               |
| ------------------ | ---------------------------- | ----------------------------------------- |
| **`playerId`**     | <code>string</code>          | Unique identifier for the player instance |
| **`isFullScreen`** | <code>boolean \| null</code> |                                           |


#### SetPlaybackQualityOptions

| Prop                   | Type                                                          | Description                               |
| ---------------------- | ------------------------------------------------------------- | ----------------------------------------- |
| **`playerId`**         | <code>string</code>                                           | Unique identifier for the player instance |
| **`suggestedQuality`** | <code><a href="#iplaybackquality">IPlaybackQuality</a></code> |                                           |


#### PlayerEvent

Base interface for events triggered by a player.

| Prop         | Type                 | Description                              |
| ------------ | -------------------- | ---------------------------------------- |
| **`target`** | <code>Element</code> | Video player corresponding to the event. |


#### PlayerEventListenerOptions

| Prop            | Type                                            | Description                               |
| --------------- | ----------------------------------------------- | ----------------------------------------- |
| **`playerId`**  | <code>string</code>                             | Unique identifier for the player instance |
| **`eventName`** | <code>keyof <a href="#events">Events</a></code> |                                           |
| **`listener`**  | <code>(event: TEvent) =&gt; void</code>         |                                           |


#### Events

* Handlers for events fired by the player.

| Prop                          | Type                                                                                                                                              | Description                                                                                                                                           |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| **`onReady`**                 | <code><a href="#playereventhandler">PlayerEventHandler</a>&lt;<a href="#playerevent">PlayerEvent</a>&gt;</code>                                   | Event fired when a player has finished loading and is ready to begin receiving API calls.                                                             |
| **`onStateChange`**           | <code><a href="#playereventhandler">PlayerEventHandler</a>&lt;<a href="#onstatechangeevent">OnStateChangeEvent</a>&gt;</code>                     | Event fired when the player's state changes.                                                                                                          |
| **`onPlaybackQualityChange`** | <code><a href="#playereventhandler">PlayerEventHandler</a>&lt;<a href="#onplaybackqualitychangeevent">OnPlaybackQualityChangeEvent</a>&gt;</code> | Event fired when the playback quality of the player changes.                                                                                          |
| **`onPlaybackRateChange`**    | <code><a href="#playereventhandler">PlayerEventHandler</a>&lt;<a href="#onplaybackratechangeevent">OnPlaybackRateChangeEvent</a>&gt;</code>       | Event fired when the playback rate of the player changes.                                                                                             |
| **`onError`**                 | <code><a href="#playereventhandler">PlayerEventHandler</a>&lt;<a href="#onerrorevent">OnErrorEvent</a>&gt;</code>                                 | Event fired when an error in the player occurs                                                                                                        |
| **`onApiChange`**             | <code><a href="#playereventhandler">PlayerEventHandler</a>&lt;<a href="#playerevent">PlayerEvent</a>&gt;</code>                                   | Event fired to indicate that the player has loaded, or unloaded, a module with exposed API methods. This currently only occurs for closed captioning. |


#### PlayerEventHandler

Handles a player event.


#### OnStateChangeEvent

Event for player state change.

| Prop       | Type                                                | Description       |
| ---------- | --------------------------------------------------- | ----------------- |
| **`data`** | <code><a href="#playerstate">PlayerState</a></code> | New player state. |


#### OnPlaybackQualityChangeEvent

Event for playback quality change.

| Prop       | Type                | Description           |
| ---------- | ------------------- | --------------------- |
| **`data`** | <code>string</code> | New playback quality. |


#### OnPlaybackRateChangeEvent

Event for playback rate change.

| Prop       | Type                | Description        |
| ---------- | ------------------- | ------------------ |
| **`data`** | <code>number</code> | New playback rate. |


#### OnErrorEvent

Event for a player error.

| Prop       | Type                                                | Description                   |
| ---------- | --------------------------------------------------- | ----------------------------- |
| **`data`** | <code><a href="#playererror">PlayerError</a></code> | Which type of error occurred. |


#### PluginListenerHandle

| Prop         | Type                                      |
| ------------ | ----------------------------------------- |
| **`remove`** | <code>() =&gt; Promise&lt;void&gt;</code> |


#### PlayerReadyEvent

| Prop           | Type                |
| -------------- | ------------------- |
| **`playerId`** | <code>string</code> |


#### PlayerStateChangeEvent

| Prop           | Type                |
| -------------- | ------------------- |
| **`playerId`** | <code>string</code> |
| **`state`**    | <code>number</code> |


#### PlayerErrorEvent

| Prop           | Type                |
| -------------- | ------------------- |
| **`playerId`** | <code>string</code> |
| **`code`**     | <code>number</code> |


#### CurrentTimeChangeEvent

| Prop              | Type                |
| ----------------- | ------------------- |
| **`playerId`**    | <code>string</code> |
| **`currentTime`** | <code>number</code> |


#### PlaybackRateChangeEvent

| Prop               | Type                |
| ------------------ | ------------------- |
| **`playerId`**     | <code>string</code> |
| **`playbackRate`** | <code>number</code> |


#### FullscreenChangeEvent

| Prop               | Type                 |
| ------------------ | -------------------- |
| **`playerId`**     | <code>string</code>  |
| **`isFullscreen`** | <code>boolean</code> |


### Type Aliases


#### YoutubePlayerEventName

Listener event names emitted by `addListener`.

<code>'playerReady' | 'playerStateChange' | 'playerError' | 'currentTimeChange' | 'playbackRateChange' | 'fullscreenChange'</code>


#### YoutubePlayerListenerEventMap

<code>{ playerReady: <a href="#playerreadyevent">PlayerReadyEvent</a>; playerStateChange: <a href="#playerstatechangeevent">PlayerStateChangeEvent</a>; playerError: <a href="#playererrorevent">PlayerErrorEvent</a>; currentTimeChange: <a href="#currenttimechangeevent">CurrentTimeChangeEvent</a>; playbackRateChange: <a href="#playbackratechangeevent">PlaybackRateChangeEvent</a>; fullscreenChange: <a href="#fullscreenchangeevent">FullscreenChangeEvent</a>; }</code>


### Enums


#### IPlaybackQuality

| Members        | Value                  | Description                           |
| -------------- | ---------------------- | ------------------------------------- |
| **`SMALL`**    | <code>'small'</code>   | Small quality (240p)                  |
| **`MEDIUM`**   | <code>'medium'</code>  | Medium quality (360p)                 |
| **`LARGE`**    | <code>'large'</code>   | Large quality (480p)                  |
| **`HD720`**    | <code>'hd720'</code>   | High definition 720p                  |
| **`HD1080`**   | <code>'hd1080'</code>  | High definition 1080p                 |
| **`HIGH_RES`** | <code>'highres'</code> | Highest resolution available (1440p+) |
| **`DEFAULT`**  | <code>'default'</code> | Default quality selected by YouTube   |


#### PlayerState

| Members         | Value           | Description                         |
| --------------- | --------------- | ----------------------------------- |
| **`UNSTARTED`** | <code>-1</code> | Video has not started (-1)          |
| **`ENDED`**     | <code>0</code>  | Video has ended (0)                 |
| **`PLAYING`**   | <code>1</code>  | Video is currently playing (1)      |
| **`PAUSED`**    | <code>2</code>  | Video is paused (2)                 |
| **`BUFFERING`** | <code>3</code>  | Video is buffering (3)              |
| **`CUED`**      | <code>5</code>  | Video is cued and ready to play (5) |


#### PlayerError

| Members                    | Value            | Description                                                                          |
| -------------------------- | ---------------- | ------------------------------------------------------------------------------------ |
| **`InvalidParam`**         | <code>2</code>   | The request contained an invalid parameter value.                                    |
| **`Html5Error`**           | <code>5</code>   | The requested content cannot be played in an HTML5 player.                           |
| **`VideoNotFound`**        | <code>100</code> | The video requested was not found.                                                   |
| **`EmbeddingNotAllowed`**  | <code>101</code> | The owner of the requested video does not allow it to be played in embedded players. |
| **`EmbeddingNotAllowed2`** | <code>150</code> | This error is the same as 101. It's just a 101 error in disguise!                    |

</docgen-api>
