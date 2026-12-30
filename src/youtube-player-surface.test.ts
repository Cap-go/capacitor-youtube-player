import { beforeEach, describe, expect, mock, test } from 'bun:test';

const calls: string[] = [];
const controllerSurfaceIds: (string | undefined)[] = [];
let mountImpl: () => Promise<string> = async () => 'same-layer';

// Mirrors the native-surface 9.0.0 controller: `mounted` flips before the native call settles.
class FakeController {
  mounted = false;
  constructor(_element: HTMLElement, options: { surfaceId?: string }) {
    controllerSurfaceIds.push(options.surfaceId);
  }
  async mount() {
    if (this.mounted) return 'same-layer';
    this.mounted = true;
    calls.push('native-mount');
    const placement = await mountImpl();
    calls.push('observers-attached');
    return placement;
  }
  async setVisible(visible: boolean) {
    if (!this.mounted && visible) return;
    calls.push(`visible:${visible}`);
  }
  async syncGeometry() {
    calls.push('sync');
  }
  async unmount() {
    if (!this.mounted) return;
    this.mounted = false;
    calls.push('unmount');
  }
}

mock.module('@capgo/capacitor-native-surface', () => ({ NativeViewController: FakeController }));

const { YoutubePlayerSurface } = await import('./youtube-player-surface');

describe('YoutubePlayerSurface', () => {
  beforeEach(() => {
    calls.length = 0;
    controllerSurfaceIds.length = 0;
    mountImpl = async () => 'same-layer';
  });

  const createSurface = () => new YoutubePlayerSurface({} as HTMLElement, { videoId: 'M7lc1UVf-VE' });

  test('exposes the surface id before the controller loads and hands it over on mount', async () => {
    const generated = createSurface();
    expect(generated.surfaceId).toMatch(/^nview_[a-z0-9]+$/);
    const custom = new YoutubePlayerSurface({} as HTMLElement, { videoId: 'M7lc1UVf-VE', surfaceId: 'feed-1' });
    expect(custom.surfaceId).toBe('feed-1');
    expect(controllerSurfaceIds).toEqual([]);

    await generated.mount();
    await custom.mount();
    expect(controllerSurfaceIds).toEqual([generated.surfaceId, 'feed-1']);
  });

  test('calls before the first mount are safe and keep the requested visibility', async () => {
    const surface = createSurface();
    await surface.syncGeometry();
    await surface.unmount();
    await surface.setVisible(false);
    expect(calls).toEqual([]);

    await surface.mount();
    expect(calls).toEqual(['visible:false', 'native-mount', 'observers-attached']);
  });

  test('rethrows a failed mount and lets a retry reach the native plugin', async () => {
    const surface = createSurface();
    const failure = new Error('native failure');
    mountImpl = async () => {
      throw failure;
    };
    expect(await surface.mount().catch((error) => error)).toBe(failure);

    mountImpl = async () => 'overlay';
    expect(await surface.mount()).toBe('overlay');
    expect(calls).toEqual(['native-mount', 'unmount', 'native-mount', 'observers-attached']);
  });

  test('unmount waits for a pending mount', async () => {
    const surface = createSurface();
    let finishMount: (placement: string) => void = () => undefined;
    mountImpl = () => new Promise((resolve) => (finishMount = resolve));

    const mounting = surface.mount();
    const unmounting = surface.unmount();
    await Bun.sleep(1);
    expect(calls).toEqual(['native-mount']);

    finishMount('same-layer');
    expect(await mounting).toBe('same-layer');
    await unmounting;
    expect(calls).toEqual(['native-mount', 'observers-attached', 'unmount']);
  });

  test('a mount requested during unmount leaves the surface mounted', async () => {
    const surface = createSurface();
    await Promise.all([surface.mount(), surface.unmount(), surface.mount()]);
    expect(calls).toEqual(['native-mount', 'observers-attached', 'unmount', 'native-mount', 'observers-attached']);
  });

  test('repeated mounts return the resolved placement until unmount', async () => {
    const surface = createSurface();
    mountImpl = async () => 'overlay';
    expect(await surface.mount()).toBe('overlay');
    expect(await surface.mount()).toBe('overlay');
    expect(calls).toEqual(['native-mount', 'observers-attached']);

    await surface.unmount();
    mountImpl = async () => 'same-layer';
    expect(await surface.mount()).toBe('same-layer');
  });
});
