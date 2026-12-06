#!/usr/bin/env bash
set -euo pipefail
serial=$(adb get-serialno)
case "$serial" in
  emulator-*) ;;
  *) echo "This synthetic probe requires an isolated emulator."; exit 1 ;;
esac
mkdir -p build/native-qa
capture_evidence() {
  adb logcat -d -s flutter:I > build/native-qa/flutter.log || true
  adb exec-out screencap -p > build/native-qa/screen.png || true
}
trap capture_evidence EXIT
adb shell wm size 1080x1920
adb shell wm density 240
package=io.github.alexcore123r.vetdosis.beta
adb uninstall "$package" >/dev/null 2>&1 || true
adb install build/app/outputs/flutter-apk/app-beta-debug.apk
adb logcat -c

wait_for_marker() {
  local marker=$1
  local log_text
  for attempt in {1..90}; do
    log_text=$(adb logcat -d -s flutter:I)
    if [[ "$log_text" == *NATIVE_DRAFT_FAIL* ]]; then
      echo "$log_text" | grep NATIVE_DRAFT
      return 1
    fi
    if [[ "$log_text" == *"$marker"* ]]; then
      echo "$marker"
      return 0
    fi
    sleep 1
  done
  echo "Timed out waiting for $marker"
  return 1
}

adb shell am start -W -n "$package/io.github.alexcore123r.vetdosis.MainActivity"
wait_for_marker NATIVE_RCP_UI_READY_1
python3 scripts/android/native_rcp_ui.py capture
wait_for_marker NATIVE_DRAFT_STAGE_1_OK
adb shell am force-stop "$package"
adb logcat -c
adb shell am start -W -n "$package/io.github.alexcore123r.vetdosis.MainActivity"
wait_for_marker NATIVE_RCP_UI_READY_2
python3 scripts/android/native_rcp_ui.py recover
wait_for_marker NATIVE_DRAFT_STAGE_2_OK
echo "UI capture, Android Keystore, process-restart recovery, scope isolation and paused clock passed."
