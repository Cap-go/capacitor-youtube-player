import { NativeViewController, type NativeViewPlacement } from '@capgo/capacitor-native-surface';

/**
 * Options for mounting a scroll-linked inline YouTube player via `@capgo/capacitor-native-surface` Mode B.
 */
export interface YoutubePlayerSurfaceOptions {
  /** YouTube video ID to play (e.g. `'dQw4w9WgXcQ'`). */
  videoId: string;
  /**
   * Automatically start playback when the player loads.
   *
   * @default false
   */
  autoplay?: boolean;
  /**
   * Display YouTube player controls.
   *
   * @default true
   */
  controls?: boolean;
  /**
   * Loop playback of the video.
   *
   * @default false
   */
  loop?: boolean;
  /**
   * Start playback muted.
   *
   * @default false
   */
  mute?: boolean;
  /**
   * Start playback position in seconds.
   */
  startSeconds?: number;
  /**
   * Enclosing overflow scroll container (`overflow-y: auto`) for iOS `same-layer` embedding
   * and viewport clipping.
   */
  scrollContainer?: HTMLElement | null;
  /**
   * Mode B native view placement strategy.
   *
   * @default 'same-layer'
   */
  placement?: NativeViewPlacement;
  /** Optional custom surface identifier (also used as `playerId` in native events). */
  surfaceId?: string;
}

/**
 * Mode B same-layer scroll-linked YouTube embed host backed by `@capgo/capacitor-native-surface`.
 *
 * Mounts a genuine `WKWebView` (iOS) / Android `WebView` hosting the official YouTube IFrame
 * Player API synchronized with a DOM placeholder element (`same-layer` by default), so inline
 * YouTube players scroll naturally inside DOM feeds and sit cleanly beneath headers and modals
 * in compliance with YouTube IFrame API Terms of Service.
 */
export class YoutubePlayerSurface {
  public readonly surfaceId: string;
  private readonly controller: NativeViewController;

  constructor(element: HTMLElement, options: YoutubePlayerSurfaceOptions) {
    const providerOptions: Record<string, string> = {
      videoId: options.videoId,
    };

    if (options.autoplay !== undefined) {
      providerOptions.autoplay = options.autoplay ? '1' : '0';
    }
    if (options.controls !== undefined) {
      providerOptions.controls = options.controls ? '1' : '0';
    }
    if (options.loop !== undefined) {
      providerOptions.loop = options.loop ? '1' : '0';
    }
    if (options.mute !== undefined) {
      providerOptions.mute = options.mute ? '1' : '0';
    }
    if (options.startSeconds !== undefined && Number.isFinite(options.startSeconds) && options.startSeconds >= 0) {
      providerOptions.startSeconds = String(Math.floor(options.startSeconds));
    }

    this.controller = new NativeViewController(element, {
      surfaceId: options.surfaceId,
      viewType: 'youtube-player',
      placement: options.placement ?? 'same-layer',
      scrollContainer: options.scrollContainer,
      options: providerOptions,
    });
    this.surfaceId = this.controller.surfaceId;
  }

  /**
   * Mount the native YouTube player view onto the DOM placeholder.
   */
  public async mount(): Promise<NativeViewPlacement> {
    return this.controller.mount();
  }

  /**
   * Toggle player visibility (for example, while a modal dialog covers the feed) without destroying playback state.
   */
  public async setVisible(visible: boolean): Promise<void> {
    await this.controller.setVisible(visible);
  }

  /**
   * Re-synchronize the native player geometry and clipping bounds with the DOM placeholder.
   */
  public async syncGeometry(): Promise<void> {
    await this.controller.syncGeometry();
  }

  /**
   * Unmount and destroy the native YouTube player view and detach DOM observers.
   */
  public async unmount(): Promise<void> {
    await this.controller.unmount();
  }
}
