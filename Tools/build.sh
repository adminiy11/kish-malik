#!/bin/sh
# Builds the app for the simulator into build/, and shows only what matters.
set -o pipefail
cd "$(dirname "$0")/.." || exit 1
xcodebuild -project Chess.xcodeproj -scheme Chess -derivedDataPath build/DerivedData \
  -destination "platform=iOS Simulator,name=${DEVICE:-iPhone 18 Pro}" "${@:-build}" 2>&1 |
  grep -E ' (error|warning): |\*\* |✘|Test run with|passed after' | grep -v 'appintents' | cut -c1-400 | sort -u
