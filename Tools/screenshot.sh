#!/bin/sh
# Starts the app in the simulator and takes a picture of it:
#
#   Tools/screenshot.sh NAME LANGUAGE
#
# With MATCH set to a saved match in JSON, the app starts with that match. ARGS
# are settings for this start only, such as "-boardStyle black".
cd "$(dirname "$0")/.." || exit 1
id=com.kishmalik.chess
device=${UDID:-booted}
mkdir -p Screenshots
xcrun simctl terminate "$device" $id 2>/dev/null
if [ -n "$MATCH" ]; then
  data=$(xcrun simctl get_app_container "$device" $id data)
  xcrun simctl spawn "$device" defaults write "$data/Library/Preferences/$id" game -string "$MATCH"
fi
xcrun simctl launch "$device" $id -AppleLanguages "($2)" $ARGS >/dev/null
sleep "${WAIT:-2}"
xcrun simctl io "$device" screenshot "Screenshots/$1.png" 2>/dev/null
