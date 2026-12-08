#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ARTIFACT_DIR="${ROOT_DIR}/artifacts/issue-95"
APK_PATH="${ROOT_DIR}/example-app/android/app/build/outputs/apk/debug/app-debug.apk"
PKG=app.capgo.youtube.player

mkdir -p "${ARTIFACT_DIR}"

if ! command -v maestro >/dev/null 2>&1; then
  curl -Ls "https://get.maestro.mobile.dev" | bash
fi
export PATH="${HOME}/.maestro/bin:${PATH}"

adb wait-for-device
adb shell 'while [[ -z $(getprop sys.boot_completed) ]]; do sleep 1; done'
adb shell input keyevent 82 || true

adb install -r "${APK_PATH}"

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

wait_for_text() {
  local text="$1"
  local timeout="$2"
  local deadline=$((SECONDS + timeout))
  while (( SECONDS < deadline )); do
    if adb shell uiautomator dump /sdcard/uidump.xml >/dev/null 2>&1; then
      adb pull /sdcard/uidump.xml "${ARTIFACT_DIR}/uidump.tmp" >/dev/null 2>&1 || true
      if grep -Fq "${text}" "${ARTIFACT_DIR}/uidump.tmp" 2>/dev/null; then
        return 0
      fi
    fi
    sleep 2
  done
  return 1
}

wait_for_resumed_activity() {
  local needle="$1"
  local timeout="$2"
  local deadline=$((SECONDS + timeout))
  while (( SECONDS < deadline )); do
    if adb shell dumpsys activity activities 2>/dev/null | grep -F "mResumedActivity" | grep -Fq "${needle}"; then
      return 0
    fi
    sleep 2
  done
  return 1
}

pick_legacy_display_mode() {
  if adb shell uiautomator dump /sdcard/uidump.xml >/dev/null 2>&1; then
    adb pull /sdcard/uidump.xml "${ARTIFACT_DIR}/uidump-setup.xml" >/dev/null 2>&1 || true
  fi
  maestro test "${ROOT_DIR}/.maestro/issue-95-legacy-fullscreen.yaml"
}

run_inline_flow() {
  local full_log="${ARTIFACT_DIR}/logcat-inline-full.txt"
  local crash_log="${ARTIFACT_DIR}/logcat-crash-inline-buffer.txt"
  adb logcat -c
  maestro test "${ROOT_DIR}/.maestro/issue-95-inline.yaml"
  if ! wait_for_text "Status: ready" 120; then
    echo "FAIL (inline): status never reached ready"
    adb exec-out screencap -p > "${ARTIFACT_DIR}/issue-95-inline.png" || true
    adb logcat -d > "${full_log}" || true
    return 1
  fi
  sleep 3
  adb exec-out screencap -p > "${ARTIFACT_DIR}/issue-95-inline.png"
  adb logcat -d > "${full_log}"
  adb logcat -d -b crash > "${crash_log}" || true
  assert_no_issue_95_failures "inline" "${full_log}" "${crash_log}"
  grep -E 'YoutubePlayer|WebViewOriginResolver|capgo|Status: ready|playerReady' "${full_log}" \
    > "${ARTIFACT_DIR}/logcat-inline-filtered.txt" || true
}

run_legacy_flow() {
  local full_log="${ARTIFACT_DIR}/logcat-legacy-full.txt"
  local crash_log="${ARTIFACT_DIR}/logcat-crash-legacy-buffer.txt"
  adb logcat -c
  adb shell am force-stop "${PKG}" || true
  pick_legacy_display_mode
  if ! wait_for_resumed_activity "YoutubePlayerActivity" 120; then
    echo "FAIL (legacy): YoutubePlayerActivity did not resume"
    adb exec-out screencap -p > "${ARTIFACT_DIR}/issue-95-legacy-fullscreen.png" || true
    adb logcat -d > "${full_log}" || true
    return 1
  fi
  sleep 3
  adb exec-out screencap -p > "${ARTIFACT_DIR}/issue-95-legacy-fullscreen.png"
  adb logcat -d > "${full_log}"
  adb logcat -d -b crash > "${crash_log}" || true
  assert_no_issue_95_failures "legacy" "${full_log}" "${crash_log}"
  grep -E 'YoutubePlayerActivity|enableAutomaticInitialization|AndroidRuntime|FATAL|capgo' "${full_log}" \
    > "${ARTIFACT_DIR}/logcat-legacy-filtered.txt" || true
}

run_inline_flow
run_legacy_flow

echo "Issue #95 emulator proofs passed (inline + legacy fullscreen)."