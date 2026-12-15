#!/bin/bash
set -euo pipefail

configuration="${1:-Release}"
if [[ $# -gt 1 || ( "$configuration" != "Debug" && "$configuration" != "Release" ) ]]; then
    echo "Usage: $0 [Debug|Release]" >&2
    exit 2
fi

marketing_version="2.0.0"
build_number="39"
minimum_macos="26.0"

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build_root="${AER_BUILD_DIR:-"$project_dir/.build"}"
mkdir -p "$build_root"
build_root="$(cd "$build_root" && pwd)"
output_dir="$build_root/$configuration"
module_cache="$build_root/ModuleCache"
sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
executable_name="AppleEventReminder"

if [[ "$configuration" == "Debug" ]]; then
    product_name="Apple Event Reminder Preview"
    bundle_id="com.highestop.apple-event-reminder.preview"
    architectures=("$(uname -m)")
    optimization=(-Onone -g -D DEBUG)
else
    product_name="Apple Event Reminder"
    bundle_id="com.highestop.apple-event-reminder"
    architectures=(arm64 x86_64)
    optimization=(-Osize -whole-module-optimization -g)
fi

app_path="$output_dir/$product_name.app"
dsym_path="$output_dir/$product_name.app.dSYM"
rm -rf "$app_path" "$dsym_path"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources" "$module_cache"
cp "$project_dir/Resources/AppIcon.icns" "$app_path/Contents/Resources/AppIcon.icns"
cp "$project_dir/Resources/icon-source/LICENSE.txt" "$app_path/Contents/Resources/Icon-LICENSE.txt"
for localization in "$project_dir"/Resources/*.lproj; do
    cp -R "$localization" "$app_path/Contents/Resources/"
    for strings in "$app_path/Contents/Resources/$(basename "$localization")"/*.strings; do
        plutil -lint -s "$strings"
    done
done

sources=()
while IFS= read -r -d '' source; do
    sources+=("$source")
done < <(find "$project_dir/App" -name '*.swift' -print0 | sort -z)
binaries=()
dsym_binaries=()

for architecture in "${architectures[@]}"; do
    architecture_dir="$output_dir/$architecture"
    mkdir -p "$architecture_dir"
    binary_path="$architecture_dir/$executable_name"
    rm -rf "$binary_path" "$binary_path.dSYM"
    # Keep SDKROOT available to Clang so the linker records the actual SDK version,
    # and run inside architecture_dir so debug module artifacts stay out of the repo root.
    (
        cd "$architecture_dir"
        xcrun --sdk macosx swiftc \
            -parse-as-library -swift-version 5 -module-name AppleEventReminder \
            -sdk "$sdk_path" -target "$architecture-apple-macos$minimum_macos" \
            -module-cache-path "$module_cache" \
            -framework AppKit -framework SwiftUI -framework EventKit \
            "${optimization[@]}" "${sources[@]}" -o "$binary_path"
    )
    # A deployment-version fallback opts the app into older system appearance.
    xcrun vtool -show-build "$binary_path" | awk -v expected="$sdk_version" '
        $1 == "sdk" { found = 1; if ($2 != expected) failed = 1 }
        END { if (!found || failed) exit 1 }
    '
    binaries+=("$binary_path")
    if [[ "$configuration" == "Release" ]]; then
        dsym_binaries+=("$binary_path.dSYM/Contents/Resources/DWARF/$executable_name")
    fi
done

if [[ ${#binaries[@]} -gt 1 ]]; then
    xcrun lipo -create "${binaries[@]}" -output "$app_path/Contents/MacOS/$executable_name"
else
    cp "${binaries[0]}" "$app_path/Contents/MacOS/$executable_name"
fi

if [[ "$configuration" == "Release" ]]; then
    # Archive universal debug symbols outside the app bundle before stripping.
    cp -R "${binaries[0]}.dSYM" "$dsym_path"
    xcrun lipo -create "${dsym_binaries[@]}" -output "$dsym_path/Contents/Resources/DWARF/$executable_name"
    # Keep Swift runtime metadata while removing removable symbol information.
    xcrun strip -S -x "$app_path/Contents/MacOS/$executable_name"
fi

cp "$project_dir/App/Info.plist" "$app_path/Contents/Info.plist"
plist_buddy=/usr/libexec/PlistBuddy
"$plist_buddy" -c "Set :CFBundleExecutable $executable_name" "$app_path/Contents/Info.plist"
"$plist_buddy" -c "Set :CFBundleIdentifier $bundle_id" "$app_path/Contents/Info.plist"
"$plist_buddy" -c "Set :CFBundleName $product_name" "$app_path/Contents/Info.plist"
"$plist_buddy" -c "Set :CFBundleDisplayName $product_name" "$app_path/Contents/Info.plist"
"$plist_buddy" -c "Set :CFBundleShortVersionString $marketing_version" "$app_path/Contents/Info.plist"
"$plist_buddy" -c "Set :CFBundleVersion $build_number" "$app_path/Contents/Info.plist"
"$plist_buddy" -c "Set :LSMinimumSystemVersion $minimum_macos" "$app_path/Contents/Info.plist"
plutil -lint "$app_path/Contents/Info.plist"

# A stable designated requirement lets local Preview builds retain their identity.
codesign --force --sign - --identifier "$bundle_id" \
    --requirements "=designated => identifier \"$bundle_id\"" "$app_path"
codesign --verify --strict "$app_path"
echo "$app_path"
