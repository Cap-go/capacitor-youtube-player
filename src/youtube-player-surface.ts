import type {
  NativeViewController,
  NativeViewBindingOptions,
  NativeViewPlacement,
} from '@capgo/capacitor-native-surface';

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
 * YouTube players scroll naturally inside DOM feeds in compliance with YouTube IFrame API Terms of Service.
 *
 * On iOS, `same-layer` places the player inside the scroll container so DOM headers and modals can
 * cover it. On Android, native-surface 9.0.0 resolves `same-layer` to a clipped overlay above the app
 * WebView: sticky headers and dialogs do not automatically cover the player, so call
 * `setVisible(false)` when opening a modal and `setVisible(true)` when closing it.
 */
export class YoutubePlayerSurface {
  public readonly surfaceId: string;
  private readonly element: HTMLElement;
  private readonly controllerOptions: NativeViewBindingOptions;
  /** Created by the first `mount()`: native-surface needs `HTMLElement` at import time, so it must not load during SSR. */
  private controller?: NativeViewController;
  /** Visibility requested before the controller exists. */
  private visible = true;
  /** The controller reports the requested placement on repeated mounts, so keep the resolved one until unmount. */
  private activePlacement?: NativeViewPlacement;
  /** Runs controller calls one at a time: overlapping mounts and unmounts would leak its DOM observers. */
  private queue: Promise<unknown> = Promise.resolve();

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

    this.surfaceId = options.surfaceId ?? `nview_${Math.random().toString(36).slice(2, 10)}`;
    this.element = element;
    this.controllerOptions = {
      surfaceId: this.surfaceId,
      viewType: 'youtube-player',
      placement: options.placement ?? 'same-layer',
      scrollContainer: options.scrollContainer,
      options: providerOptions,
    };
  }

  /**
   * Mount the native YouTube player view onto the DOM placeholder and return its resolved placement.
   * Calling it again while mounted returns the same placement. A failed mount can be retried.
   */
  public async mount(): Promise<NativeViewPlacement> {
    return this.enqueue(async () => {
      if (this.activePlacement) return this.activePlacement;
      const controller = await this.loadController();
      try {
        const placement = await controller.mount();
        // Native mounts always start visible and the controller drops updates while unmounted, so send the
        // requested visibility now. Otherwise an Android overlay hidden before mounting would cover an open modal.
        await controller.syncGeometry();
        this.activePlacement = placement;
        return placement;
      } catch (error) {
        // The controller marks itself mounted before the native call, so reset it or a retry would be a no-op.
        await controller.unmount().catch(() => undefined);
        throw error;
      }
    });
  }

  /**
   * Manually toggle player visibility without destroying playback state. This does not change DOM stacking:
   * on Android, call it whenever a modal or header has to cover the player.
   */
  public async setVisible(visible: boolean): Promise<void> {
    await this.enqueue(async () => {
      this.visible = visible;
      await this.controller?.setVisible(visible);
    });
  }

  /**
   * Re-synchronize the native player geometry and clipping bounds with the DOM placeholder.
   */
  public async syncGeometry(): Promise<void> {
    await this.enqueue(async () => this.controller?.syncGeometry());
  }

  /**
   * Unmount and destroy the native YouTube player view and detach DOM observers. Waits for a pending `mount()` first.
   */
  public async unmount(): Promise<void> {
    await this.enqueue(async () => {
      this.activePlacement = undefined;
      await this.controller?.unmount();
    });
  }

  private async loadController(): Promise<NativeViewController> {
    if (!this.controller) {
      const { NativeViewController } = await import('@capgo/capacitor-native-surface');
      const controller = new NativeViewController(this.element, this.controllerOptions);
      await controller.setVisible(this.visible);
      this.controller = controller;
    }
    return this.controller;
  }

  private enqueue<T>(operation: () => Promise<T>): Promise<T> {
    const result = this.queue.then(operation);
    this.queue = result.catch(() => undefined);
    return result;
  }
}
