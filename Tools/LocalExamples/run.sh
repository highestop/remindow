#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
tool=Tools/LocalExamples
out="${AER_BUILD_DIR:-.build}/LocalExamples"
mkdir -p "$out/ModuleCache"
out="$(cd "$out" && pwd -P)"
args=(-swift-version 5 -parse-as-library -D DEBUG -module-cache-path "$out/ModuleCache"
      App/Rules/*.swift App/Debug/PreviewFixtures.swift "$tool/Plan.swift")
if [[ $# -eq 1 && $1 == --test ]]; then
    xcrun swiftc "${args[@]}" "$tool/Tests.swift" -o "$out/tests"
    exec "$out/tests"
fi
bundle="$out/AER Local Examples.app"
mkdir -p "$bundle/Contents/MacOS"
cp "$tool/Info.plist" "$bundle/Contents/"
xcrun swiftc "${args[@]}" App/Store/EventKitSnapshot.swift "$tool/LocalExamples.swift" \
    -o "$bundle/Contents/MacOS/LocalExamples"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
exec "$bundle/Contents/MacOS/LocalExamples" "$@"
