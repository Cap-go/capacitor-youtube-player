import { expect, test } from 'bun:test';

// Runs in its own process: other test files mock native-surface, and this has to load the real dependency.
test('the package root loads without DOM globals', () => {
  const script = `
    const { YoutubePlayer, YoutubePlayerSurface } = await import('./index.ts');
    const surface = new YoutubePlayerSurface({}, { videoId: 'M7lc1UVf-VE', surfaceId: 'feed-1' });
    console.log(JSON.stringify([typeof HTMLElement, typeof window, typeof YoutubePlayer.addListener, surface.surfaceId]));
  `;
  const { exitCode, stdout, stderr } = Bun.spawnSync([process.execPath, '-e', script], { cwd: import.meta.dir });

  expect(stderr.toString()).toBe('');
  expect(exitCode).toBe(0);
  expect(JSON.parse(stdout.toString())).toEqual(['undefined', 'undefined', 'function', 'feed-1']);
});
