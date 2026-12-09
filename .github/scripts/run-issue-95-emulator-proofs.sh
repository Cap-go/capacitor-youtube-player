#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ARTIFACT_DIR="${ROOT_DIR}/artifacts/issue-95"
ANDROID_DIR="${ROOT_DIR}/example-app/android"
PKG=app.capgo.youtube.player
TEST_PKG="${PKG}.test"
TEST_CLASS=app.capgo.youtube.player.Issue95EmulatorFlowsTest
PROOF_DIR=issue95-proof

mkdir -p "${ARTIFACT_DIR}"

adb wait-for-device
adb shell 'while [[ -z $(getprop sys.boot_completed) ]]; do sleep 1; done'
adb shell input keyevent 82 || true

adb uninstall "${PKG}" >/dev/null 2>&1 || true
adb uninstall "${PKG}.test" >/dev/null 2>&1 || true

assert_no_issue_95_failures() {
  local tag="$1"
  local logfile="$2"
  local crashfile="$3"

  cp "${logfile}" "${ARTIFACT_DIR}/logcat-${tag}.txt"
  cp "${crashfile}" "${ARTIFACT_DIR}/logcat-crash-${tag}.txt"

  if grep -E 'WebViewMethodCalledOnWrongThreadException|A WebView method was called on thread' "${logfile}" >/dev/null; then
    echo "FAIL (${tag}): WebView thread violation in logcat"
    grep -E 'WebViewMethodCalledOnWrongThreadException|A WebView method was called on thread' "${logfile}" || true
    return 1
  fi
  if grep -F 'enableAutomaticInitialization' "${logfile}" | grep -E 'IllegalStateException|FATAL EXCEPTION|AndroidRuntime' >/dev/null; then
    echo "FAIL (${tag}): enableAutomaticInitialization crash in logcat"
    grep -F 'enableAutomaticInitialization' "${logfile}" || true
    return 1
  fi
  if grep -E 'FATAL EXCEPTION: main' "${logfile}" | grep -F "${PKG}" >/dev/null; then
    echo "FAIL (${tag}): fatal exception for ${PKG}"
    grep -E 'FATAL EXCEPTION: main' -A 20 "${logfile}" | head -n 40 || true
    return 1
  fi
  if [ -s "${crashfile}" ] && grep -F "${PKG}" "${crashfile}" >/dev/null; then
    echo "FAIL (${tag}): crash buffer contains ${PKG}"
    cat "${crashfile}"
    return 1
  fi
  return 0
}

run_instrumentation_test() {
  local method="$1"
  adb logcat -c
  adb shell am force-stop "${PKG}" || true
  if ! (
    cd "${ANDROID_DIR}"
    ./gradlew :app:connectedDebugAndroidTest \
      -Pandroid.testInstrumentationRunnerArguments.class="${TEST_CLASS}#${method}"
  ); then
    adb exec-out screencap -p > "${ARTIFACT_DIR}/failure-${method}.png" || true
    adb logcat -d > "${ARTIFACT_DIR}/logcat-failure-${method}.txt" || true
    return 1
  fi
}

pull_flow_screenshot() {
  local shot="$1"
  local cache_rel="cache/${PROOF_DIR}/${shot}"
  local files_rel="files/${PROOF_DIR}/${shot}"
  local min_bytes=10000
  local pulled=0

  if adb exec-out run-as "${PKG}" cat "${cache_rel}" > "${ARTIFACT_DIR}/${shot}" 2>/dev/null; then
    pulled=1
  elif adb exec-out run-as "${TEST_PKG}" cat "${files_rel}" > "${ARTIFACT_DIR}/${shot}" 2>/dev/null; then
    pulled=1
  elif adb exec-out run-as "${PKG}" cat "${files_rel}" > "${ARTIFACT_DIR}/${shot}" 2>/dev/null; then
    pulled=1
  elif adb pull "/sdcard/Android/data/${PKG}/cache/${PROOF_DIR}/${shot}" "${ARTIFACT_DIR}/${shot}" >/dev/null 2>&1; then
    pulled=1
  fi
  if [ "${pulled}" -ne 1 ]; then
    echo "FAIL: could not pull ${shot} from ${TEST_PKG} or ${PKG} (save before teardown)"
    return 1
  fi
  local size
  size="$(wc -c < "${ARTIFACT_DIR}/${shot}" | tr -d ' ')"
  if [ "${size}" -lt "${min_bytes}" ]; then
    echo "FAIL: ${shot} is only ${size} bytes (expected at least ${min_bytes})"
    return 1
  fi
}

capture_after_flow() {
  local tag="$1"
  local full_log="${ARTIFACT_DIR}/logcat-${tag}-full.txt"
  local crash_log="${ARTIFACT_DIR}/logcat-crash-${tag}-buffer.txt"
  adb logcat -d > "${full_log}"
  adb logcat -d -b crash > "${crash_log}" || true
  assert_no_issue_95_failures "${tag}" "${full_log}" "${crash_log}"
}

run_instrumentation_test issue95_inlineInitialize
pull_flow_screenshot issue-95-inline.png
capture_after_flow inline
grep -E 'YoutubePlayer|WebViewOriginResolver|capgo|playerReady|Status' "${ARTIFACT_DIR}/logcat-inline.txt" \
  > "${ARTIFACT_DIR}/logcat-inline-filtered.txt" || true

run_instrumentation_test issue95_legacyFullscreenInitialize
pull_flow_screenshot issue-95-legacy-fullscreen.png
capture_after_flow legacy
grep -E 'YoutubePlayerActivity|enableAutomaticInitialization|AndroidRuntime|FATAL|capgo' "${ARTIFACT_DIR}/logcat-legacy.txt" \
  > "${ARTIFACT_DIR}/logcat-legacy-filtered.txt" || true

echo "Issue #95 emulator proofs passed (inline + legacy fullscreen)."