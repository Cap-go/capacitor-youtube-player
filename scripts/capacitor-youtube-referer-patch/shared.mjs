import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

export const PATCH_MARKER = 'CAPGO_YOUTUBE_REFERER_PATCH';
export const PATCH_HOST_REVISION = 'googlevideo.com';
export const SUPPORTED_CAPACITOR_MAJOR = '9.';
export const ERROR_PREFIX = '[YoutubePlayer]';
/**
 * YouTube rejects embeds whose Referer is youtube.com itself ("Error code: 152 - 4", EMBEDDER_IDENTITY_DENIED)
 * and embeds without a Referer ("Error 153"). The default must be a valid non-YouTube http(s) origin.
 */
export const DEFAULT_REFERER = 'https://localhost';
export const LEGACY_DEFAULT_REFERER = 'https://www.youtube.com';
const LEGACY_DEFAULT_REFERER_CONFIG_READ = `"refererHeader", "${LEGACY_DEFAULT_REFERER}"`;
const CURRENT_DEFAULT_REFERER_CONFIG_READ = `"refererHeader", "${DEFAULT_REFERER}"`;

/**
 * Move a patched Capacitor file from the legacy youtube.com default Referer to the current default.
 * @param {string} content
 * @returns {string}
 */
export function migrateDefaultReferer(content) {
  return content.split(LEGACY_DEFAULT_REFERER_CONFIG_READ).join(CURRENT_DEFAULT_REFERER_CONFIG_READ);
}

/**
 * Raised when Capacitor native sources do not look like the code this patch was written for.
 * The sync hook skips the affected platform (leaving its files untouched) instead of failing.
 */
export class PatchAnchorError extends Error {
  constructor(message) {
    super(message);
    this.name = 'PatchAnchorError';
  }
}

/**
 * Call written by plugin releases up to 9.0.0 into HttpRequestHandler.swift.
 * `CapacitorUrlRequest` has no `url` member (it wraps a `URLRequest` in `request`), so Swift fails to compile.
 */
export const BROKEN_IOS_REQUEST_URL_CALL = 'applyYoutubePlayerDefaultRequestHeaders(&headers, request.url, config)';
export const FIXED_IOS_REQUEST_URL_CALL = 'applyYoutubePlayerDefaultRequestHeaders(&headers, request.request.url, config)';

/**
 * The URLRequest overload is called from WebViewAssetHandler.swift, so it cannot be file-private in HttpRequestHandler.swift.
 */
export const BROKEN_IOS_URL_REQUEST_HELPER =
  'private func applyYoutubePlayerDefaultRequestHeaders(_ request: inout URLRequest, _ config: InstanceConfiguration?) {';
export const FIXED_IOS_URL_REQUEST_HELPER =
  'func applyYoutubePlayerDefaultRequestHeaders(_ request: inout URLRequest, _ config: InstanceConfiguration?) {';

const BROKEN_PATCH_SNIPPETS = [
  BROKEN_IOS_REQUEST_URL_CALL,
  BROKEN_IOS_URL_REQUEST_HELPER,
  LEGACY_DEFAULT_REFERER_CONFIG_READ,
];

/** @param {string | null | undefined} host */
export function isYoutubeRelatedHost(host) {
  if (!host) {
    return false;
  }
  const normalized = host.toLowerCase();
  const exactHosts = new Set([
    'youtube.com',
    'youtube-nocookie.com',
    'youtu.be',
    'googlevideo.com',
    'ytimg.com',
    'gstatic.com',
  ]);
  for (const exact of exactHosts) {
    if (normalized === exact || normalized.endsWith(`.${exact}`)) {
      return true;
    }
  }
  return false;
}

/**
 * List Capacitor native files that still miss the patch marker.
 * @param {string} rootDir
 * @param {Array<{ targets: Array<[string, Function]> }>} installedPlatforms
 * @returns {string[]}
 */
export function isRefererPatchMarkerPresent(content) {
  return content.includes(PATCH_MARKER);
}

export function isRefererPatchHostListCurrent(content) {
  return content.includes(PATCH_HOST_REVISION);
}

/**
 * HttpRequestHandler patches must include the expanded YouTube host list.
 * @param {string} relativePath
 * @returns {boolean}
 */
export function requiresRefererPatchHostRevision(relativePath) {
  return (
    relativePath.includes('HttpRequestHandler.swift') || relativePath.includes('HttpRequestHandler.java')
  );
}

/**
 * @param {string} content
 * @param {string} relativePath
 * @returns {boolean}
 */
export function isRefererPatchContentCurrent(content, relativePath) {
  if (!isRefererPatchMarkerPresent(content)) {
    return false;
  }
  if (requiresRefererPatchHostRevision(relativePath) && !isRefererPatchHostListCurrent(content)) {
    return false;
  }
  if (BROKEN_PATCH_SNIPPETS.some((snippet) => content.includes(snippet))) {
    return false;
  }
  return true;
}

export function listUnpatchedRefererTargets(rootDir, installedPlatforms) {
  const unpatched = [];
  for (const { targets } of installedPlatforms) {
    for (const [relativePath] of targets) {
      const file = path.join(rootDir, relativePath);
      if (fileExists(file) && !isRefererPatchContentCurrent(readText(file), relativePath)) {
        unpatched.push(relativePath);
      }
    }
  }
  return unpatched;
}

export const IOS_PACKAGE_JSON = path.join('node_modules', '@capacitor', 'ios', 'package.json');
export const ANDROID_PACKAGE_JSON = path.join('node_modules', '@capacitor', 'android', 'package.json');

/**
 * Read a UTF-8 text file.
 * @param {string} file
 * @returns {string}
 */
export function readText(file) {
  return fs.readFileSync(file, 'utf8');
}

/**
 * Write a UTF-8 text file atomically.
 * The content goes to a temporary file in the same directory, which then replaces the target with a rename,
 * so a failed write (for example a full disk) never leaves a truncated target behind.
 * The temporary file gets the original file permissions before the rename, whatever the umask is.
 * @param {string} file
 * @param {string} content
 */
export function writeText(file, content) {
  const tempFile = path.join(path.dirname(file), `.${path.basename(file)}.${process.pid}.capgo-tmp`);
  try {
    const mode = fs.existsSync(file) ? fs.statSync(file).mode : undefined;
    fs.writeFileSync(tempFile, content, mode === undefined ? undefined : { mode });
    if (mode !== undefined) {
      // writeFileSync applies the umask to the new file, so set the original permissions explicitly.
      fs.chmodSync(tempFile, mode & 0o7777);
    }
    fs.renameSync(tempFile, file);
  } catch (error) {
    fs.rmSync(tempFile, { force: true });
    throw error;
  }
}

/**
 * Check whether a file exists.
 * @param {string} file
 * @returns {boolean}
 */
export function fileExists(file) {
  return fs.existsSync(file);
}

/**
 * Read a JSON file.
 * @param {string} file
 * @returns {any}
 */
export function readJSON(file) {
  return JSON.parse(readText(file));
}

/**
 * Parse the Capacitor config string passed through the hook environment.
 * @param {string | undefined} rawValue
 * @returns {Record<string, any>}
 */
export function parseCapacitorConfig(rawValue) {
  if (!rawValue) {
    return {};
  }

  try {
    return JSON.parse(rawValue);
  } catch (error) {
    throw new Error(`Unable to parse CAPACITOR_CONFIG: ${error.message}`);
  }
}

/**
 * Extract the plugin patch config from the Capacitor config object.
 * @param {Record<string, any>} config
 * @returns {{ enabled: boolean, refererHeader: string }}
 */
export function getPatchConfig(config) {
  const pluginConfig = config?.plugins?.YoutubePlayer ?? {};

  return {
    enabled: pluginConfig.patchRefererHeader === true,
    refererHeader: typeof pluginConfig.refererHeader === 'string' ? pluginConfig.refererHeader : DEFAULT_REFERER,
  };
}

/**
 * Replace a single expected snippet or throw if the source no longer matches.
 * @param {string} content
 * @param {string} searchValue
 * @param {string} replacementValue
 * @param {string} label
 * @returns {string}
 */
export function replaceOnce(content, searchValue, replacementValue, label) {
  if (!content.includes(searchValue)) {
    throw new PatchAnchorError(`Unable to apply patch: missing expected snippet for ${label}`);
  }

  return content.replace(searchValue, replacementValue);
}

/**
 * Ensure a Capacitor package is installed and matches the supported major.
 * @param {string} rootDir
 * @param {string} packageJsonPath
 */
export function ensureSupportedCapacitorVersion(rootDir, packageJsonPath) {
  const file = path.join(rootDir, packageJsonPath);
  if (!fileExists(file)) {
    throw new Error(`Unable to find ${packageJsonPath}. Install Capacitor before running sync/update.`);
  }

  const { version } = readJSON(file);
  if (typeof version !== 'string' || !version.startsWith(SUPPORTED_CAPACITOR_MAJOR)) {
    throw new Error(
      `Unsupported Capacitor package version "${version}" in ${packageJsonPath}. This patch currently supports Capacitor 9.x only.`,
    );
  }
}

/**
 * Compute a patched file in memory without writing it.
 * @param {string} rootDir
 * @param {string} relativePath
 * @param {(content: string) => string} patcher
 * @returns {{ file: string, relativePath: string, original: string, updated: string }}
 */
export function planPatch(rootDir, relativePath, patcher) {
  const file = path.join(rootDir, relativePath);
  if (!fileExists(file)) {
    throw new PatchAnchorError(`Unable to find ${relativePath} in ${rootDir}`);
  }

  const original = readText(file);
  return { file, relativePath, original, updated: patcher(original) };
}

/**
 * Apply a patch function to a file relative to the consuming app root.
 * @param {string} rootDir
 * @param {string} relativePath
 * @param {(content: string) => string} patcher
 * @returns {boolean}
 */
export function applyPatch(rootDir, relativePath, patcher) {
  const plan = planPatch(rootDir, relativePath, patcher);
  if (plan.updated !== plan.original) {
    writeText(plan.file, plan.updated);
    return true;
  }

  return false;
}

/**
 * Ensures a patch failure message starts with the `[YoutubePlayer]` prefix exactly once.
 * @param {unknown} error
 * @returns {Error}
 */
export function withYoutubePlayerPrefix(error) {
  const message = error instanceof Error ? error.message : String(error);
  if (message.startsWith(ERROR_PREFIX)) {
    return error instanceof Error ? error : new Error(message);
  }
  return new Error(`${ERROR_PREFIX} ${message}`, { cause: error });
}
