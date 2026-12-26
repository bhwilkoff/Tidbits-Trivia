#!/usr/bin/env bash
# What tools/preflight.py runs for the Apple app: the project file lists every source file, the Core
# tests pass on the Mac (they open no window), and the app compiles for iPhone, Mac, and Apple TV.
#   bash tools/apple_compiles.sh
set -euo pipefail
cd "$(dirname "$0")/.."
project=TidbitsTrivia.xcodeproj/project.pbxproj
work=$(mktemp -d)
cp "$project" "$work/project.pbxproj"
# xcodegen gives AppVersion.xcconfig a new made-up id each time, and names one group after this
# folder, so neither counts as a difference and the file is always put back.
trap 'cp "$work/project.pbxproj" "$project"; rm -rf "$work"' EXIT
xcodegen generate --quiet
same() { sed -E "s/TEMP_[0-9A-F-]+/TEMP/g; s/Tidbits-Trivia|$(basename "$PWD" | sed 's/[^A-Za-z0-9_-]/./g')/FOLDER/g" "$1"; }
if ! diff <(same "$work/project.pbxproj") <(same "$project") > "$work/diff"; then
  grep '^[<>]' "$work/diff" | grep -oE '/\* [^*]+ \*/' | sort -u | head -8 || true
  echo "::error::The project file is out of date. Run xcodegen generate, and commit TidbitsTrivia.xcodeproj."
  exit 1
fi
build() { python3 tools/devlease.py build -- xcodebuild "$@" -project TidbitsTrivia.xcodeproj -scheme TidbitsTrivia -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO -quiet; }
build test -destination platform=macOS -only-testing:TidbitsTriviaTests
for platform in macOS iOS tvOS; do
  build build -destination "generic/platform=$platform"
done
