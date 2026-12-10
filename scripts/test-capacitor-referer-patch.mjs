import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test, { after } from 'node:test';
import { fileURLToPath } from 'node:url';

import { applyCapacitorYoutubeRefererPatch } from './apply-capacitor-youtube-referer-patch.mjs';
import { ANDROID_PATCH_TARGETS } from './capacitor-youtube-referer-patch/android.mjs';
import { IOS_PATCH_TARGETS } from './capacitor-youtube-referer-patch/ios.mjs';
import {
  BROKEN_IOS_REQUEST_URL_CALL,
  BROKEN_IOS_URL_REQUEST_HELPER,
  FIXED_IOS_REQUEST_URL_CALL,
  FIXED_IOS_URL_REQUEST_HELPER,
  DEFAULT_REFERER,
  LEGACY_DEFAULT_REFERER,
  ensureSupportedCapacitorVersion,
  isYoutubeRelatedHost,
  IOS_PACKAGE_JSON,
  listUnpatchedRefererTargets,
  withYoutubePlayerPrefix,
  writeText,
} from './capacitor-youtube-referer-patch/shared.mjs';

const tempRoots = [];

/** Create a temp app root and remove it once the test run ends, even when a test fails. */
function makeTempRoot(prefix) {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
  tempRoots.push(tempRoot);
  return tempRoot;
}

after(() => {
  for (const tempRoot of tempRoots) {
    fs.rmSync(tempRoot, { recursive: true, force: true });
  }
});

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const fixtureFiles = [
  ['node_modules/@capacitor/ios/package.json', 'node_modules/@capacitor/ios/package.json'],
  [
    'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift',
    'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift',
  ],
  [
    'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/CapacitorUrlRequest.swift',
    'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/CapacitorUrlRequest.swift',
  ],
  [
    'node_modules/@capacitor/ios/Sources/Capacitor/WebViewAssetHandler.swift',
    'node_modules/@capacitor/ios/Sources/Capacitor/WebViewAssetHandler.swift',
  ],
  [
    'node_modules/@capacitor/ios/Sources/Capacitor/CAPBridgeViewController.swift',
    'node_modules/@capacitor/ios/Sources/Capacitor/CAPBridgeViewController.swift',
  ],
  ['node_modules/@capacitor/android/package.json', 'node_modules/@capacitor/android/package.json'],
  [
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java',
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java',
  ],
  [
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/WebViewLocalServer.java',
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/WebViewLocalServer.java',
  ],
];

const iosFixtureFiles = fixtureFiles.filter(([sourceRelativePath]) => sourceRelativePath.includes('/ios/'));
const androidFixtureFiles = fixtureFiles.filter(([sourceRelativePath]) => sourceRelativePath.includes('/android/'));

function copyFixture(tempRoot, files = fixtureFiles) {
  for (const [sourceRelativePath, targetRelativePath] of files) {
    const source = path.join(repoRoot, sourceRelativePath);
    const target = path.join(tempRoot, targetRelativePath);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.copyFileSync(source, target);
  }
}

function readPatchedFile(tempRoot, relativePath) {
  return fs.readFileSync(path.join(tempRoot, relativePath), 'utf8');
}

test('skips patching when the workaround is disabled and support is not installed', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-disabled-');
  copyFixture(tempRoot);

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: false,
      },
    },
  });

  assert.equal(result.applied, false);
  assert.equal(result.changedFiles.length, 0);
});

test('patches the relevant Capacitor native files when enabled', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-enabled-');
  copyFixture(tempRoot);

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  });

  assert.equal(result.applied, true);
  assert.equal(result.changedFiles.length, 5);

  assert.match(
    readPatchedFile(tempRoot, 'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift'),
    /CAPGO_YOUTUBE_REFERER_PATCH/,
  );
  assert.match(
    readPatchedFile(tempRoot, 'node_modules/@capacitor/ios/Sources/Capacitor/WebViewAssetHandler.swift'),
    /setRequestConfiguration/,
  );
  assert.match(
    readPatchedFile(tempRoot, 'node_modules/@capacitor/ios/Sources/Capacitor/CAPBridgeViewController.swift'),
    /setRequestConfiguration\(configuration\)/,
  );
  assert.match(
    readPatchedFile(
      tempRoot,
      'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java',
    ),
    /applyYoutubePlayerDefaultRequestHeaders/,
  );
  assert.match(
    readPatchedFile(
      tempRoot,
      'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/WebViewLocalServer.java',
    ),
    /applyYoutubePlayerDefaultRequestHeaders\(headers, bridge, url\)/,
  );
});

test('is idempotent once the patch has been applied', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-idempotent-');
  copyFixture(tempRoot);

  const config = {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  };

  const first = applyCapacitorYoutubeRefererPatch(tempRoot, config);
  const second = applyCapacitorYoutubeRefererPatch(tempRoot, config);

  assert.equal(first.changedFiles.length, 5);
  assert.equal(second.changedFiles.length, 0);
  assert.equal(second.alreadyPatched, true);
});

test('patches only iOS files when Android is not installed', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-ios-only-');
  copyFixture(tempRoot, iosFixtureFiles);

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  });

  assert.equal(result.applied, true);
  assert.deepEqual(result.changedFiles.sort(), [
    'node_modules/@capacitor/ios/Sources/Capacitor/CAPBridgeViewController.swift',
    'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift',
    'node_modules/@capacitor/ios/Sources/Capacitor/WebViewAssetHandler.swift',
  ]);
});

test('Capacitor 9 fixtures match the supported patch major', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-cap9-');
  copyFixture(tempRoot, iosFixtureFiles);

  assert.doesNotThrow(() => ensureSupportedCapacitorVersion(tempRoot, IOS_PACKAGE_JSON));
});

test('recognizes YouTube streaming and asset hosts', () => {
  assert.equal(isYoutubeRelatedHost('www.youtube.com'), true);
  assert.equal(isYoutubeRelatedHost('r4---sn-test.googlevideo.com'), true);
  assert.equal(isYoutubeRelatedHost('i.ytimg.com'), true);
  assert.equal(isYoutubeRelatedHost('www.gstatic.com'), true);
  assert.equal(isYoutubeRelatedHost('example.com'), false);
});

test('leaves no unpatched Capacitor files on Capacitor 9 fixtures when enabled', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-verify-');
  copyFixture(tempRoot);

  applyCapacitorYoutubeRefererPatch(tempRoot, {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  });

  const unpatched = listUnpatchedRefererTargets(tempRoot, [
    { targets: IOS_PATCH_TARGETS },
    { targets: ANDROID_PATCH_TARGETS },
  ]);
  assert.deepEqual(unpatched, []);
});

test('detects missing patch markers before cap sync applies them', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-missing-markers-');
  copyFixture(tempRoot);

  const unpatched = listUnpatchedRefererTargets(tempRoot, [
    { targets: IOS_PATCH_TARGETS },
    { targets: ANDROID_PATCH_TARGETS },
  ]);
  assert.equal(unpatched.length, 5);
});

test('upgrades a legacy patch to include streaming and asset hosts', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-upgrade-');
  copyFixture(tempRoot);

  const config = {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  };

  applyCapacitorYoutubeRefererPatch(tempRoot, config);
  const handlerPath = 'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift';
  const streamingHosts = `        host == "googlevideo.com" ||
        host.hasSuffix(".googlevideo.com") ||
        host == "ytimg.com" ||
        host.hasSuffix(".ytimg.com") ||
        host == "gstatic.com" ||
        host.hasSuffix(".gstatic.com")`;
  const legacyHandler = readPatchedFile(tempRoot, handlerPath).replace(` ||
${streamingHosts}`, '');
  fs.writeFileSync(path.join(tempRoot, handlerPath), legacyHandler);
  assert.doesNotMatch(legacyHandler, /googlevideo\.com/);

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, config);
  assert.equal(result.changedFiles.includes(handlerPath), true);
  assert.match(readPatchedFile(tempRoot, handlerPath), /googlevideo\.com/);
});

test('patches include googlevideo host matching after apply', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-hosts-');
  copyFixture(tempRoot);

  applyCapacitorYoutubeRefererPatch(tempRoot, {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  });

  const iosHandler = readPatchedFile(
    tempRoot,
    'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift',
  );
  assert.match(iosHandler, /googlevideo\.com/);
});

test('patches only Android files when iOS is not installed', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-android-only-');
  copyFixture(tempRoot, androidFixtureFiles);

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, {
    plugins: {
      YoutubePlayer: {
        patchRefererHeader: true,
      },
    },
  });

  assert.equal(result.applied, true);
  assert.deepEqual(result.changedFiles.sort(), [
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/WebViewLocalServer.java',
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java',
  ]);
});

test('prefixes patch failures with [YoutubePlayer] exactly once', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-errors-');

  assert.throws(
    () => applyCapacitorYoutubeRefererPatch(tempRoot, { plugins: { YoutubePlayer: { patchRefererHeader: true } } }),
    (error) => error.message.startsWith('[YoutubePlayer] Unable to find') && !error.message.includes('[YoutubePlayer] [YoutubePlayer]'),
  );

  const alreadyPrefixed = new Error('[YoutubePlayer] already prefixed');
  assert.equal(withYoutubePlayerPrefix(alreadyPrefixed), alreadyPrefixed);
  assert.equal(withYoutubePlayerPrefix(new Error('boom')).message, '[YoutubePlayer] boom');
  assert.equal(withYoutubePlayerPrefix('plain').message, '[YoutubePlayer] plain');
});

test('writes patched files atomically and never leaves a partial file or temp file', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-atomic-');
  const target = path.join(tempRoot, 'WebViewAssetHandler.swift');
  fs.writeFileSync(target, 'original');
  fs.chmodSync(target, 0o640);
  writeText(target, 'patched');
  assert.equal(fs.readFileSync(target, 'utf8'), 'patched');
  assert.equal(fs.statSync(target).mode & 0o777, 0o640);
  assert.deepEqual(fs.readdirSync(tempRoot), ['WebViewAssetHandler.swift']);

  const blocked = path.join(tempRoot, 'Blocked.swift');
  fs.mkdirSync(blocked);
  fs.writeFileSync(path.join(blocked, 'keep'), 'keep');
  assert.throws(() => writeText(blocked, 'patched'));
  assert.equal(fs.readFileSync(path.join(blocked, 'keep'), 'utf8'), 'keep');
  assert.deepEqual(fs.readdirSync(tempRoot).sort(), ['Blocked.swift', 'WebViewAssetHandler.swift']);
});

const iosHandlerPath = 'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/HttpRequestHandler.swift';
const iosUrlRequestPath = 'node_modules/@capacitor/ios/Sources/Capacitor/Plugins/CapacitorUrlRequest.swift';
const enabledConfig = { plugins: { YoutubePlayer: { patchRefererHeader: true } } };

test('iOS patch reads the URL through members that exist on the real CapacitorUrlRequest', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-cap9-url-');
  copyFixture(tempRoot, iosFixtureFiles);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  const urlRequestSource = readPatchedFile(tempRoot, iosUrlRequestPath);
  assert.match(urlRequestSource, /open class CapacitorUrlRequest\b/);
  assert.match(urlRequestSource, /public var request: URLRequest/);
  assert.doesNotMatch(urlRequestSource, /\bvar url\b/, 'CapacitorUrlRequest has no `url` member in Capacitor 9');

  const patched = readPatchedFile(tempRoot, iosHandlerPath);
  assert.ok(patched.includes(FIXED_IOS_REQUEST_URL_CALL));
  assert.ok(!patched.includes(BROKEN_IOS_REQUEST_URL_CALL));
  assert.doesNotMatch(patched, /applyYoutubePlayerDefaultRequestHeaders\(&headers, request\.url\b/);
});

test('shares the URLRequest helper across Capacitor files instead of keeping it file-private', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-visibility-');
  copyFixture(tempRoot, iosFixtureFiles);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  const handler = readPatchedFile(tempRoot, iosHandlerPath);
  const assetHandler = readPatchedFile(
    tempRoot,
    'node_modules/@capacitor/ios/Sources/Capacitor/WebViewAssetHandler.swift',
  );
  assert.match(assetHandler, /applyYoutubePlayerDefaultRequestHeaders\(&urlRequest, requestConfiguration\)/);
  assert.ok(handler.includes(FIXED_IOS_URL_REQUEST_HELPER));
  assert.ok(!handler.includes(BROKEN_IOS_URL_REQUEST_HELPER));
});

test('repairs the file-private URLRequest helper written by earlier plugin releases', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-visibility-repair-');
  copyFixture(tempRoot, iosFixtureFiles);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  fs.writeFileSync(
    path.join(tempRoot, iosHandlerPath),
    readPatchedFile(tempRoot, iosHandlerPath).replace(FIXED_IOS_URL_REQUEST_HELPER, BROKEN_IOS_URL_REQUEST_HELPER),
  );
  assert.deepEqual(listUnpatchedRefererTargets(tempRoot, [{ targets: IOS_PATCH_TARGETS }]), [iosHandlerPath]);

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);
  assert.deepEqual(result.changedFiles, [iosHandlerPath]);
  assert.ok(readPatchedFile(tempRoot, iosHandlerPath).includes(FIXED_IOS_URL_REQUEST_HELPER));
});

test('repairs the request.url call written by earlier plugin releases', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-repair-');
  copyFixture(tempRoot);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  const brokenHandler = readPatchedFile(tempRoot, iosHandlerPath).replace(
    FIXED_IOS_REQUEST_URL_CALL,
    BROKEN_IOS_REQUEST_URL_CALL,
  );
  fs.writeFileSync(path.join(tempRoot, iosHandlerPath), brokenHandler);
  assert.deepEqual(
    listUnpatchedRefererTargets(tempRoot, [{ targets: IOS_PATCH_TARGETS }]),
    [iosHandlerPath],
  );

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);
  assert.deepEqual(result.changedFiles, [iosHandlerPath]);
  const repaired = readPatchedFile(tempRoot, iosHandlerPath);
  assert.ok(repaired.includes(FIXED_IOS_REQUEST_URL_CALL));
  assert.ok(!repaired.includes(BROKEN_IOS_REQUEST_URL_CALL));
  assert.deepEqual(listUnpatchedRefererTargets(tempRoot, [{ targets: IOS_PATCH_TARGETS }]), []);
});

test('repairs a legacy patch that has both the old host list and the request.url call', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-repair-legacy-');
  copyFixture(tempRoot, iosFixtureFiles);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  const legacy = readPatchedFile(tempRoot, iosHandlerPath)
    .replace(FIXED_IOS_REQUEST_URL_CALL, BROKEN_IOS_REQUEST_URL_CALL)
    .replace(
      / \|\|\n\s+host == "googlevideo\.com"[\s\S]*?host\.hasSuffix\("\.gstatic\.com"\)/,
      '',
    );
  assert.doesNotMatch(legacy, /googlevideo\.com/);
  fs.writeFileSync(path.join(tempRoot, iosHandlerPath), legacy);

  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);
  const repaired = readPatchedFile(tempRoot, iosHandlerPath);
  assert.ok(repaired.includes(FIXED_IOS_REQUEST_URL_CALL));
  assert.match(repaired, /googlevideo\.com/);
});

test('skips iOS without touching files when CapacitorUrlRequest has a different shape', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-skip-shape-');
  copyFixture(tempRoot);
  const urlRequestFile = path.join(tempRoot, iosUrlRequestPath);
  fs.writeFileSync(
    urlRequestFile,
    fs.readFileSync(urlRequestFile, 'utf8').replace('public var request: URLRequest', 'public var urlRequest: URLRequest'),
  );

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  assert.equal(result.skipped.length, 1);
  assert.equal(result.skipped[0].platform, 'ios');
  assert.match(result.skipped[0].reason, /CapacitorUrlRequest no longer exposes/);
  assert.equal(result.applied, true, 'Android is still patched');
  assert.ok(result.changedFiles.every((file) => file.includes('/android/')));
  assert.doesNotMatch(readPatchedFile(tempRoot, iosHandlerPath), /CAPGO_YOUTUBE_REFERER_PATCH/);
});

test('skips iOS atomically when one of the Capacitor anchors is not recognized', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-skip-anchor-');
  copyFixture(tempRoot, iosFixtureFiles);
  const bridgeFile = path.join(
    tempRoot,
    'node_modules/@capacitor/ios/Sources/Capacitor/CAPBridgeViewController.swift',
  );
  fs.writeFileSync(
    bridgeFile,
    fs.readFileSync(bridgeFile, 'utf8').replace('assetHandler.setServerUrl(configuration.serverURL)', '// moved'),
  );

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);

  assert.equal(result.applied, false);
  assert.deepEqual(result.changedFiles, []);
  assert.match(result.skipped[0].reason, /missing expected snippet for iOS CAPBridgeViewController/);
  for (const [, relativePath] of iosFixtureFiles) {
    assert.doesNotMatch(readPatchedFile(tempRoot, relativePath), /CAPGO_YOUTUBE_REFERER_PATCH/);
  }
});

test('sync hook prints a [YoutubePlayer] skip message and exits cleanly for unrecognized iOS code', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-skip-cli-');
  copyFixture(tempRoot, iosFixtureFiles);
  const urlRequestFile = path.join(tempRoot, iosUrlRequestPath);
  fs.writeFileSync(
    urlRequestFile,
    fs.readFileSync(urlRequestFile, 'utf8').replace('public var request: URLRequest', 'public var other: URLRequest'),
  );

  const result = spawnSync(process.execPath, [path.join(repoRoot, 'scripts', 'apply-capacitor-youtube-referer-patch.mjs')], {
    env: {
      ...process.env,
      CAPACITOR_ROOT_DIR: tempRoot,
      CAPACITOR_CONFIG: JSON.stringify(enabledConfig),
    },
    encoding: 'utf8',
  });
  assert.equal(result.status, 0);
  assert.match(result.stderr, /^\[YoutubePlayer\] Skipped the Capacitor ios Referer patch: .*left unchanged/);
  assert.doesNotMatch(readPatchedFile(tempRoot, iosHandlerPath), /CAPGO_YOUTUBE_REFERER_PATCH/);
});

test('rejects unsupported Capacitor majors with a [YoutubePlayer] message', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-cap8-');
  copyFixture(tempRoot, iosFixtureFiles);
  const packageFile = path.join(tempRoot, IOS_PACKAGE_JSON);
  fs.writeFileSync(packageFile, JSON.stringify({ ...JSON.parse(fs.readFileSync(packageFile, 'utf8')), version: '8.6.3' }));

  assert.throws(
    () => applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig),
    /^Error: \[YoutubePlayer\] Unsupported Capacitor package version "8\.6\.3"/,
  );
  assert.doesNotMatch(readPatchedFile(tempRoot, iosHandlerPath), /CAPGO_YOUTUBE_REFERER_PATCH/);
});

test('default Referer is a non-YouTube origin that YouTube accepts', () => {
  assert.equal(new URL(DEFAULT_REFERER).protocol, 'https:');
  assert.ok(!new URL(DEFAULT_REFERER).hostname.endsWith('youtube.com'));

  const tempRoot = makeTempRoot('youtube-player-patch-default-referer-');
  copyFixture(tempRoot);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);
  const androidHandlerPath =
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java';
  assert.ok(readPatchedFile(tempRoot, iosHandlerPath).includes(`"refererHeader", "${DEFAULT_REFERER}"`));
  assert.ok(readPatchedFile(tempRoot, androidHandlerPath).includes(`"refererHeader", "${DEFAULT_REFERER}"`));
});

test('migrates patches that default the Referer to youtube.com (error 152-4)', () => {
  const tempRoot = makeTempRoot('youtube-player-patch-default-referer-migrate-');
  copyFixture(tempRoot);
  applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);
  const androidHandlerPath =
    'node_modules/@capacitor/android/capacitor/src/main/java/com/getcapacitor/plugin/util/HttpRequestHandler.java';

  for (const file of [iosHandlerPath, androidHandlerPath]) {
    fs.writeFileSync(
      path.join(tempRoot, file),
      readPatchedFile(tempRoot, file).replace(`"refererHeader", "${DEFAULT_REFERER}"`, `"refererHeader", "${LEGACY_DEFAULT_REFERER}"`),
    );
  }
  assert.deepEqual(
    listUnpatchedRefererTargets(tempRoot, [{ targets: IOS_PATCH_TARGETS }, { targets: ANDROID_PATCH_TARGETS }]).sort(),
    [androidHandlerPath, iosHandlerPath].sort(),
  );

  const result = applyCapacitorYoutubeRefererPatch(tempRoot, enabledConfig);
  assert.deepEqual(result.changedFiles.sort(), [androidHandlerPath, iosHandlerPath].sort());
  for (const file of [iosHandlerPath, androidHandlerPath]) {
    assert.ok(readPatchedFile(tempRoot, file).includes(`"refererHeader", "${DEFAULT_REFERER}"`));
    assert.ok(!readPatchedFile(tempRoot, file).includes(LEGACY_DEFAULT_REFERER));
  }
});
