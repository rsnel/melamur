#!/bin/bash
# Walk through MelaMur's main screens on an emulator and print screenshots into
# the log as base64 between "=== SHOT <name> ===" and "=== END ===" lines.
# Usage: tools/screens.sh <debug apk>
set -u
APK="$1"
PKG=it.snel.melamur.debug
OUT=$(mktemp -d)
adb install -r -g "$APK" >/dev/null
adb shell pm grant $PKG android.permission.ACCESS_FINE_LOCATION 2>/dev/null
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>/dev/null
# a position in Valletta, so the map and "my location" have something to show
adb emu geo fix 14.5146 35.8989 2>/dev/null

shot() {   # shot <name>
  sleep "${2:-2}"
  adb exec-out screencap -p > "$OUT/$1.png"
  convert "$OUT/$1.png" -resize 45% "$OUT/$1.small.png"
  echo "=== SHOT $1 ==="; base64 -w 120 "$OUT/$1.small.png"; echo "=== END ==="
}
tap_text() {   # tap the first view whose text or content-desc matches (regex)
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  local b
  b=$(adb shell cat /sdcard/ui.xml | tr '>' '\n' | grep -E "(text|content-desc)=\"($1)\"" | head -1 \
      | sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/')
  if [ -z "$b" ]; then
    echo "(no view '$1'; on screen: $(adb shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="[^"]+"' | head -25 | tr '\n' ' '))"
    return 1
  fi
  set -- $b
  adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 ))
}
run_app() {
  adb shell am force-stop $PKG
  adb shell am start -n $PKG/it.snel.melamur.SplashActivity >/dev/null
  sleep 8
}

for theme in light dark; do
  if [ $theme = dark ]; then adb shell cmd uimode night yes; else adb shell cmd uimode night no; fi
  run_app
  shot ${theme}_1_start 1
  # first start: privacy consent, then "select the dataset" (there is none on the emulator)
  tap_text 'No thanks.*|Le grazzi.*' && shot ${theme}_2_after_consent
  adb shell input keyevent BACK; sleep 1
  shot ${theme}_3_explore_map
  tap_text 'Ivvjaġġa|Navigate' && shot ${theme}_4_navigate
  tap_text 'Esplora|Explore'
  tap_text 'Menu' && shot ${theme}_5_menu
  tap_text 'Settings' && shot ${theme}_5b_settings
  adb shell input keyevent BACK; sleep 1
  # the text view: pull from the right edge
  adb shell input swipe 1075 1300 300 1300 300; shot ${theme}_6_text
  adb shell input swipe 5 1300 800 1300 300; sleep 1
  # switch to English with the flag and look at Navigate again
  tap_text 'Lingwa.*|Language.*'; sleep 4
  tap_text 'Navigate|Ivvjaġġa' && shot ${theme}_7_navigate_lang
  tap_text 'Lingwa.*|Language.*'; sleep 4
done
echo "done"
