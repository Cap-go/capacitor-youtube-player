import { beforeEach, describe, expect, mock, test } from 'bun:test';

const calls: string[] = [];
const controllerSurfaceIds: (string | undefined)[] = [];
let mountImpl: () => Promise<string> = async () => 'same-layer';
let updateImpl: () => Promise<void> = async () => undefined;

// Mirrors the native-surface 9.0.0 controller: `mounted` flips before the native call settles, updates are dropped
// while unmounted, and mounting never sends the visibility. No observer ever fires a follow-up update here.
class FakeController {
  mounted = false;
  visible = true;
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
    this.visible = visible;
    await this.syncGeometry();
  }
  async syncGeometry() {
    if (!this.mounted) return;
    calls.push(`native-update:${this.visible}`);
    await updateImpl();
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
    updateImpl = async () => undefined;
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
    expect(calls).toEqual(['native-mount', 'observers-attached', 'native-update:false']);
  });

  test('mount resolves only after the hidden state reached the native view, including on remount', async () => {
    const surface = createSurface();
    const mountWhileUpdateIsPending = async () => {
      calls.length = 0;
      let finishUpdate: () => void = () => undefined;
      updateImpl = () => new Promise((resolve) => (finishUpdate = resolve));
      let resolved = false;
      const mounting = surface.mount().then(() => (resolved = true));
      await Bun.sleep(1);
      expect(calls).toEqual(['native-mount', 'observers-attached', 'native-update:false']);
      expect(resolved).toBe(false);
      finishUpdate();
      await mounting;
      updateImpl = async () => undefined;
    };

    await surface.setVisible(false);
    await mountWhileUpdateIsPending();

    // Hidden while mounted, then remounted.
    await surface.unmount();
    await mountWhileUpdateIsPending();

    // Shown again while mounted, then hidden while unmounted.
    await surface.setVisible(true);
    await surface.unmount();
    await surface.setVisible(false);
    await mountWhileUpdateIsPending();
  });

  test('a failed visibility update unmounts the native view and can be retried', async () => {
    const surface = createSurface();
    const failure = new Error('update failure');
    await surface.setVisible(false);
    updateImpl = async () => {
      throw failure;
    };
    expect(await surface.mount().catch((error) => error)).toBe(failure);
    expect(calls).toEqual(['native-mount', 'observers-attached', 'native-update:false', 'unmount']);

    calls.length = 0;
    updateImpl = async () => undefined;
    expect(await surface.mount()).toBe('same-layer');
    expect(calls).toEqual(['native-mount', 'observers-attached', 'native-update:false']);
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
    expect(calls).toEqual(['native-mount', 'unmount', 'native-mount', 'observers-attached', 'native-update:true']);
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
    expect(calls).toEqual(['native-mount', 'observers-attached', 'native-update:true', 'unmount']);
  });

  test('a mount requested during unmount leaves the surface mounted', async () => {
    const surface = createSurface();
    await Promise.all([surface.mount(), surface.unmount(), surface.mount()]);
    expect(calls).toEqual([
      'native-mount',
      'observers-attached',
      'native-update:true',
      'unmount',
      'native-mount',
      'observers-attached',
      'native-update:true',
    ]);
  });

  test('repeated mounts return the resolved placement until unmount', async () => {
    const surface = createSurface();
    mountImpl = async () => 'overlay';
    expect(await surface.mount()).toBe('overlay');
    expect(await surface.mount()).toBe('overlay');
    expect(calls).toEqual(['native-mount', 'observers-attached', 'native-update:true']);

    await surface.unmount();
    mountImpl = async () => 'same-layer';
    expect(await surface.mount()).toBe('same-layer');
  });
});
