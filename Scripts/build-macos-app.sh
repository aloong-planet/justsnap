#!/bin/bash

set -euo pipefail

if [[ $# -ne 7 ]]; then
    echo "Usage: $0 arm64 <version> <build-version> <feed-url> <sparkle-public-key> <output-app> release|development" >&2
    exit 64
fi

architecture="$1"
version="$2"
build_version="$3"
feed_url="$4"
sparkle_public_key="$5"
output_app="$6"
identity="$7"
project_root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=Scripts/application-identity.sh
source "$project_root/Scripts/application-identity.sh"
scratch_path="${JUSTSNAP_SCRATCH_PATH:-$project_root/.build}"

case "$architecture" in
    arm64) ;;
    *)
        echo "Unsupported architecture: $architecture" >&2
        exit 64
        ;;
esac
application_identity "$identity" || exit 64

build_architecture() {
    local triple="$1"
    local sdk
    sdk="$(DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun --sdk macosx --show-sdk-path)"
    # macOS draws an app as the SDK version in its executable says. The build system that is the default since Xcode 27
    # links without naming the SDK to clang, which then records the deployment target in its place
    # (swiftlang/swift-driver#2240). verify-macos-app.sh checks the recorded version.
    local link_sdk=(-Xswiftc -Xclang-linker -Xswiftc -isysroot -Xswiftc -Xclang-linker -Xswiftc "$sdk")
    if [[ "$triple" == "arm64-apple-macosx14.4" \
        && "$(/usr/bin/uname -m)" == "arm64" ]]; then
        DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
            /usr/bin/xcrun swift build \
                --scratch-path "$scratch_path" \
                --disable-build-manifest-caching \
                --configuration release \
                --product JustSnapApp \
                -Xswiftc -warnings-as-errors \
                -Xcc -Wall -Xcc -Wextra -Xcc -Werror \
                "${link_sdk[@]}"
        return
    fi
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun swift build \
            --scratch-path "$scratch_path" \
            --disable-build-manifest-caching \
            --configuration release \
            --triple "$triple" \
            --product JustSnapApp \
            -Xswiftc -warnings-as-errors \
            -Xcc -Wall -Xcc -Wextra -Xcc -Werror \
            "${link_sdk[@]}"
}

release_bin_path() {
    local triple="$1"
    if [[ "$triple" == "arm64-apple-macosx14.4" \
        && "$(/usr/bin/uname -m)" == "arm64" ]]; then
        DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
            /usr/bin/xcrun swift build \
                --scratch-path "$scratch_path" \
                --disable-build-manifest-caching \
                --configuration release \
                --show-bin-path
        return
    fi
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun swift build \
            --scratch-path "$scratch_path" \
            --disable-build-manifest-caching \
            --configuration release \
            --triple "$triple" \
            --show-bin-path
}

build_architecture arm64-apple-macosx14.4
arm64_bin="$(release_bin_path arm64-apple-macosx14.4)"

staging_root="$(mktemp -d "${TMPDIR:-/tmp}/justsnap-app.XXXXXX")"
cleanup() {
    rm -rf "$staging_root"
}
trap cleanup EXIT

app="$staging_root/JustSnap.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"

cp "$arm64_bin/JustSnapApp" "$app/Contents/MacOS/JustSnapApp"

resource_bundle="$arm64_bin/JustSnap_JustSnapUI.bundle"
if [[ ! -d "$resource_bundle" ]]; then
    echo "Missing JustSnap UI resource bundle: $resource_bundle" >&2
    exit 1
fi
/usr/bin/ditto "$resource_bundle" "$app/Contents/Resources/$(basename "$resource_bundle")"
for locale in en zh-Hans; do
    localized_resources="$app/Contents/Resources/$locale.lproj"
    mkdir -p "$localized_resources"
    cp \
        "$project_root/Distribution/$locale.lproj/InfoPlist.strings" \
        "$localized_resources/InfoPlist.strings"
done
cp "$project_root/Distribution/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"

sparkle_framework="$scratch_path/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
if [[ ! -d "$sparkle_framework" ]]; then
    echo "Missing resolved Sparkle framework: $sparkle_framework" >&2
    exit 1
fi
/usr/bin/ditto "$sparkle_framework" "$app/Contents/Frameworks/Sparkle.framework"

cp "$project_root/Distribution/Info.plist" "$app/Contents/Info.plist"
entitlements="$staging_root/JustSnap.entitlements"
stamp_application_identity "$identity" "$app/Contents/Info.plist" "$entitlements"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :SUFeedURL $feed_url" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $sparkle_public_key" "$app/Contents/Info.plist"
printf 'APPL????' > "$app/Contents/PkgInfo"

sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/Current"
for signable in \
    "$sparkle/XPCServices/Downloader.xpc" \
    "$sparkle/XPCServices/Installer.xpc" \
    "$sparkle/Updater.app" \
    "$sparkle/Autoupdate" \
    "$app/Contents/Frameworks/Sparkle.framework"; do
    /usr/bin/codesign \
        --force \
        --preserve-metadata=identifier,entitlements,requirements \
        --sign - \
        "$signable"
done
# No --deep: it would stamp the app's sandbox entitlements on Sparkle's helpers signed above, and a sandboxed installer
# cannot obtain the administrator authorization the update needs.
/usr/bin/codesign \
    --force \
    --sign - \
    --entitlements "$entitlements" \
    "$app"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$app"

if [[ -e "$output_app" ]]; then
    echo "Output app already exists: $output_app" >&2
    exit 73
fi
mkdir -p "$(dirname "$output_app")"
/usr/bin/ditto "$app" "$output_app"
