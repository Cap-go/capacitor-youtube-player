import path from 'node:path';
import process from 'node:process';
import { pathToFileURL } from 'node:url';

import {
  ANDROID_PACKAGE_JSON,
  IOS_PACKAGE_JSON,
  PATCH_MARKER,
  PatchAnchorError,
  ensureSupportedCapacitorVersion,
  fileExists,
  getPatchConfig,
  listUnpatchedRefererTargets,
  parseCapacitorConfig,
  planPatch,
  readText,
  writeText,
  withYoutubePlayerPrefix,
} from './capacitor-youtube-referer-patch/shared.mjs';
import { ANDROID_PATCH_TARGETS } from './capacitor-youtube-referer-patch/android.mjs';
import { IOS_PATCH_TARGETS, assertIosPatchPreconditions } from './capacitor-youtube-referer-patch/ios.mjs';

const PLATFORM_PATCHES = [
  {
    name: 'ios',
    packageJsonPath: IOS_PACKAGE_JSON,
    targets: IOS_PATCH_TARGETS,
    assertPreconditions: assertIosPatchPreconditions,
  },
  {
    name: 'android',
    packageJsonPath: ANDROID_PACKAGE_JSON,
    targets: ANDROID_PATCH_TARGETS,
  },
];

function isAlreadyPatched(rootDir) {
  return PLATFORM_PATCHES.flatMap(({ targets }) => targets.map(([relativePath]) => relativePath))
    .map((relativePath) => path.join(rootDir, relativePath))
    .filter(fileExists)
    .some((file) => readText(file).includes(PATCH_MARKER));
}

function getInstalledPlatformPatches(rootDir) {
  return PLATFORM_PATCHES.filter(({ packageJsonPath }) => fileExists(path.join(rootDir, packageJsonPath)));
}

export function applyCapacitorYoutubeRefererPatch(rootDir, config = {}) {
  try {
    return applyPatchesToApp(rootDir, config);
  } catch (error) {
    throw withYoutubePlayerPrefix(error);
  }
}

function applyPatchesToApp(rootDir, config) {
  const patchConfig = getPatchConfig(config);
  const alreadyPatched = isAlreadyPatched(rootDir);

  if (!patchConfig.enabled && !alreadyPatched) {
    return {
      applied: false,
      alreadyPatched: false,
      enabled: false,
      refererHeader: patchConfig.refererHeader,
      changedFiles: [],
      skipped: [],
    };
  }

  const installedPlatforms = getInstalledPlatformPatches(rootDir);
  if (installedPlatforms.length === 0) {
    throw new Error('Unable to find `@capacitor/ios` or `@capacitor/android` in the app root.');
  }

  const changedFiles = [];
  const skipped = [];
  const patchedPlatforms = [];

  for (const platform of installedPlatforms) {
    ensureSupportedCapacitorVersion(rootDir, platform.packageJsonPath);

    try {
      platform.assertPreconditions?.(rootDir);
      // Plan every file in memory first so an unrecognized Capacitor file never leaves a half patched platform.
      const plans = platform.targets.map(([relativePath, patcher]) => planPatch(rootDir, relativePath, patcher));
      for (const plan of plans) {
        if (plan.updated !== plan.original) {
          writeText(plan.file, plan.updated);
          changedFiles.push(plan.relativePath);
        }
      }
      patchedPlatforms.push(platform);
    } catch (error) {
      if (!(error instanceof PatchAnchorError)) {
        throw error;
      }
      skipped.push({ platform: platform.name, reason: error.message });
    }
  }

  if (patchConfig.enabled) {
    const unpatched = listUnpatchedRefererTargets(rootDir, patchedPlatforms);
    if (unpatched.length > 0) {
      throw new Error(
        `[YoutubePlayer] plugins.YoutubePlayer.patchRefererHeader is enabled but the Capacitor Referer patch is not installed in:\n${unpatched.map((file) => `  - ${file}`).join('\n')}\nInstall @capgo/capacitor-youtube-player, then run npx cap sync. This is unrelated to npm allowScripts.`,
      );
    }
  }

  return {
    applied: patchedPlatforms.length > 0,
    alreadyPatched,
    enabled: patchConfig.enabled,
    refererHeader: patchConfig.refererHeader,
    changedFiles,
    skipped,
  };
}

function main() {
  const rootDir = process.env.CAPACITOR_ROOT_DIR;
  if (!rootDir) {
    console.log('[YoutubePlayer] Skipping Referer patch: CAPACITOR_ROOT_DIR is not set.');
    return;
  }

  const config = parseCapacitorConfig(process.env.CAPACITOR_CONFIG);
  const result = applyCapacitorYoutubeRefererPatch(rootDir, config);

  for (const { platform, reason } of result.skipped) {
    console.warn(
      `[YoutubePlayer] Skipped the Capacitor ${platform} Referer patch: ${reason}. The ${platform} Capacitor files were left unchanged, so the Referer workaround is not active there. Please report the installed @capacitor/${platform} version at https://github.com/Cap-go/capacitor-youtube-player/issues.`,
    );
  }

  if (!result.applied && result.skipped.length > 0) {
    return;
  }

  if (!result.applied) {
    console.log('[YoutubePlayer] Capacitor Referer patch is disabled. Set plugins.YoutubePlayer.patchRefererHeader=true to enable it.');
    return;
  }

  if (result.changedFiles.length > 0) {
    console.log(
      `[YoutubePlayer] Applied optional Capacitor Referer patch for YouTube hosts (${result.refererHeader}).`,
    );
    for (const file of result.changedFiles) {
      console.log(`[YoutubePlayer] Patched ${file}`);
    }
    return;
  }

  console.log(
    `[YoutubePlayer] Capacitor Referer patch support is already installed. Runtime flag is ${
      result.enabled ? 'enabled' : 'disabled'
    }.`,
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    main();
  } catch (error) {
    console.error(withYoutubePlayerPrefix(error).message);
    process.exit(1);
  }
}
