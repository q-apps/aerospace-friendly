#!/usr/bin/env bash
# Like run-debug.sh, but builds with optimizations (-c release), so that AeroSpace feels as fast as the release app.
# No codesign certificate and no Xcode project are required. Tests are not built
cd "$(dirname "$0")"
source ./script/setup.sh

./generate.sh --ignore-xcodeproj
swift build -c release --product AeroSpaceApp
swift build -c release --product aerospace
bin_path="$(swift build -c release --show-bin-path)"

rm -rf .fast && mkdir .fast
cp -r "$bin_path/aerospace" .fast
cp -r "$bin_path/AeroSpaceApp" .fast

./.fast/AeroSpaceApp "$@"
