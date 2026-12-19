#!/bin/bash
# Captures App Store screenshots of the REAL Release app using live TVmaze + Korean Movies catalog
# (no demo notice, no ad placeholders, no fake production Supabase accounts).
# Usage: Scripts/capture_appstore_screenshots.sh <sim-udid> <path-to.app> <out-dir>
set -euo pipefail

SIM="$1"
APP="$2"
OUT_DIR="$3"
BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")

mkdir -p "$OUT_DIR"
xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1 || true
xcrun simctl status_bar "$SIM" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 || true
xcrun simctl ui "$SIM" appearance light || true
xcrun simctl uninstall "$SIM" "$BID" 2>/dev/null || true
xcrun simctl install "$SIM" "$APP"

capture() {
  local scenario="$1"
  local filename="$2"
  local settle_secs="$3"
  local target="$OUT_DIR/$filename.png"
  echo "=== Capturing $filename (scenario: $scenario, settle: ${settle_secs}s) ==="
  xcrun simctl terminate "$SIM" "$BID" 2>/dev/null || true
  sleep 1
  xcrun simctl launch "$SIM" "$BID" -screenshot-live "$scenario" -AppleLanguages "(en)" -AppleLocale "en_US"

  # Wait until the app leaves the ~165KB UILaunchScreen (Intel simulator can take 15-40s on cold launch)
  local elapsed=0
  local max_wait=60
  while [ "$elapsed" -lt "$max_wait" ]; do
    sleep 3
    elapsed=$((elapsed + 3))
    xcrun simctl io "$SIM" screenshot "$target" >/dev/null 2>&1 || true
    local sz
    sz=$(stat -f%z "$target" 2>/dev/null || echo 0)
    if [ "$sz" -gt 220000 ]; then
      echo "  UI rendered after ${elapsed}s (${sz} bytes); waiting ${settle_secs}s for live posters..."
      break
    fi
  done

  sleep "$settle_secs"
  xcrun simctl io "$SIM" screenshot "$target"
  ls -lh "$target"
}

capture "home" "01_home" 10
capture "movies-discover" "02_movies" 10
capture "discover" "03_discover" 10
capture "drama" "04_drama" 10
capture "movie" "05_movie" 8
capture "log" "06_log" 8
capture "diary" "07_diary" 6
capture "community" "08_community" 6
capture "profile" "09_profile" 6
capture "paywall" "10_paywall" 6
capture "onboarding" "11_onboarding" 8

xcrun simctl terminate "$SIM" "$BID" 2>/dev/null || true
echo "Captured $(ls -1 "$OUT_DIR"/*.png | wc -l | tr -d ' ') screenshots in $OUT_DIR"
