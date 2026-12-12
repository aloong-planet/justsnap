#!/bin/bash

set -euo pipefail

if [[ $# -ne 6 ]]; then
    echo "Usage: $0 <version> <build-version> <appcast-base-url> <download-base-url> <sparkle-public-key> <output-directory>" >&2
    exit 64
fi

version="$1"
build_version="$2"
appcast_base_url="${3%/}"
download_base_url="${4%/}"
sparkle_public_key="$5"
output_root="$6"
project_root="$(cd "$(dirname "$0")/.." && pwd)"
scratch_path="${JUSTSNAP_SCRATCH_PATH:-$project_root/.build}"
signing_identity="${MACOS_SIGNING_IDENTITY:-}"
notary_profile="${MACOS_NOTARY_PROFILE:-}"
sparkle_private_key_file="${SPARKLE_PRIVATE_KEY_FILE:-}"
provisioning_profile="${MACOS_PROVISIONING_PROFILE:-}"
sparkle_tools="$scratch_path/artifacts/sparkle/Sparkle/bin"

require_value() {
    local name="$1"
    local value="$2"
    if [[ -z "$value" ]]; then
        echo "Missing required release configuration: $name" >&2
        exit 78
    fi
}

require_https() {
    local name="$1"
    local value="$2"
    if [[ "$value" != https://* || "$value" == *invalid* || "$value" == *example.com* ]]; then
        echo "$name must be a non-placeholder HTTPS URL: $value" >&2
        exit 78
    fi
}

require_value MACOS_SIGNING_IDENTITY "$signing_identity"
require_value MACOS_NOTARY_PROFILE "$notary_profile"
require_value SPARKLE_PRIVATE_KEY_FILE "$sparkle_private_key_file"
require_value MACOS_PROVISIONING_PROFILE "$provisioning_profile"
require_https appcast-base-url "$appcast_base_url"
require_https download-base-url "$download_base_url"
[[ -f "$sparkle_private_key_file" ]]
[[ -f "$provisioning_profile" ]]
[[ -x "$sparkle_tools/generate_appcast" ]]
[[ -x "$sparkle_tools/sign_update" ]]
if [[ -e "$output_root" ]]; then
    echo "Output directory already exists: $output_root" >&2
    exit 73
fi

derived_public_key="$({
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun swift "$project_root/Scripts/derive-sparkle-public-key.swift" \
        "$sparkle_private_key_file"
} 2>/dev/null)"
if [[ "$derived_public_key" != "$sparkle_public_key" ]]; then
    echo "Sparkle public key does not match the supplied private key." >&2
    exit 78
fi

DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
    /usr/bin/xcrun swift build \
        --scratch-path "$scratch_path" \
        --disable-build-manifest-caching \
        --configuration release \
        --product JustSnapSigningTool \
        -Xswiftc -warnings-as-errors
signing_tool_bin="$({
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun swift build \
            --scratch-path "$scratch_path" \
            --disable-build-manifest-caching \
            --configuration release \
            --show-bin-path
})/JustSnapSigningTool"
[[ -x "$signing_tool_bin" ]]

staging_root="$(mktemp -d "${TMPDIR:-/tmp}/justsnap-release.XXXXXX")"
publish_staging=""
cleanup() {
    rm -rf "$staging_root"
    if [[ -n "$publish_staging" ]]; then
        rm -rf "$publish_staging"
    fi
}
trap cleanup EXIT
mkdir -p "$staging_root/apps" "$staging_root/dmgs" "$staging_root/appcasts"

sign_application() {
    local app="$1"
    local signing_metadata="$2"
    "$project_root/Scripts/sign-developer-id-app.sh" \
        "$app" \
        "$signing_identity" \
        "$provisioning_profile" \
        "$signing_tool_bin" \
        "$signing_metadata"
}

notarize_and_staple() {
    local submission="$1"
    local staple_target="$2"
    local log="$3"
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun notarytool submit "$submission" \
            --keychain-profile "$notary_profile" \
            --wait \
            --output-format json > "$log"
    local status
    status="$(/usr/bin/plutil -extract status raw -o - "$log")"
    if [[ "$status" != "Accepted" ]]; then
        echo "Apple notarization did not return Accepted for $submission: $status" >&2
        exit 1
    fi
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun stapler staple "$staple_target"
    DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        /usr/bin/xcrun stapler validate "$staple_target"
}

create_dmg() {
    local app="$1"
    local dmg="$2"
    (
        local staging
        staging="$(mktemp -d "${TMPDIR:-/tmp}/justsnap-release-dmg.XXXXXX")"
        trap 'rm -rf "$staging"' EXIT
        /usr/bin/ditto "$app" "$staging/JustSnap.app"
        ln -s /Applications "$staging/Applications"
        /usr/bin/hdiutil create \
            -quiet \
            -fs HFS+ \
            -format UDZO \
            -volname JustSnap \
            -srcfolder "$staging" \
            "$dmg"
    )
}

verify_final_dmg() {
    local dmg="$1"
    local architecture="$2"
    local feed_url="$3"
    local signing_metadata="$4"
    (
        local mountpoint
        local attached=false
        mountpoint="$(mktemp -d "${TMPDIR:-/tmp}/justsnap-release-mount.XXXXXX")"
        cleanup_mount() {
            if [[ "$attached" == true ]]; then
                /usr/bin/hdiutil detach -quiet "$mountpoint" || true
            fi
            rmdir "$mountpoint" 2>/dev/null || true
        }
        trap cleanup_mount EXIT
        /usr/bin/hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mountpoint" "$dmg"
        attached=true
        "$project_root/Scripts/verify-macos-app.sh" \
            "$mountpoint/JustSnap.app" \
            "$architecture" \
            "$version" \
            "$build_version" \
            "$feed_url" \
            "$sparkle_public_key" \
            release \
            "$signing_metadata" \
            "$signing_identity"
        /usr/sbin/spctl --assess --type execute --verbose=4 "$mountpoint/JustSnap.app"
        DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
            /usr/bin/xcrun stapler validate "$mountpoint/JustSnap.app"
        /usr/bin/hdiutil detach -quiet "$mountpoint"
        attached=false
        rmdir "$mountpoint"
    )
    /usr/sbin/spctl --assess --type open --context context:primary-signature \
        --verbose=4 "$dmg"
}

architecture=arm64
feed_url="$appcast_base_url/appcast-$architecture.xml"
app="$staging_root/apps/$architecture/JustSnap.app"
signing_metadata="$staging_root/apps/signing-$architecture.plist"
"$project_root/Scripts/build-macos-app.sh" \
    "$architecture" \
    "$version" \
    "$build_version" \
    "$feed_url" \
    "$sparkle_public_key" \
    "$app" \
    release
sign_application "$app" "$signing_metadata"
"$app/Contents/MacOS/JustSnapApp" \
    --verify-data-protection-keychain
app_zip="$staging_root/apps/JustSnap-$version-mac-$architecture.zip"
/usr/bin/ditto -c -k --keepParent "$app" "$app_zip"
notarize_and_staple \
    "$app_zip" \
    "$app" \
    "$staging_root/apps/notary-$architecture.json"

dmg="$staging_root/dmgs/JustSnap-$version-mac-$architecture.dmg"
create_dmg "$app" "$dmg"
/usr/bin/codesign --force --timestamp --sign "$signing_identity" "$dmg"
notarize_and_staple \
    "$dmg" \
    "$dmg" \
    "$staging_root/dmgs/notary-$architecture.json"
verify_final_dmg "$dmg" "$architecture" "$feed_url" "$signing_metadata"

appcast_directory="$staging_root/appcasts/$architecture"
mkdir -p "$appcast_directory"
/usr/bin/ditto "$dmg" "$appcast_directory/$(basename "$dmg")"
/bin/bash "$project_root/Scripts/generate-release-appcast.sh" \
    "$sparkle_tools/generate_appcast" \
    "$sparkle_private_key_file" \
    "$download_base_url" \
    "$architecture" \
    "$appcast_directory"
appcast="$appcast_directory/appcast-$architecture.xml"
enclosure_url="$(/usr/bin/xmllint --xpath \
    'string(//*[local-name()="enclosure"]/@url)' "$appcast")"
enclosure_signature="$(/usr/bin/xmllint --xpath \
    'string(//*[local-name()="enclosure"]/@*[local-name()="edSignature"])' \
    "$appcast")"
minimum_system_version="$(/usr/bin/xmllint --xpath \
    'string(//*[local-name()="minimumSystemVersion"])' "$appcast")"
expected_url="$download_base_url/$(basename "$dmg")"
if [[ "$enclosure_url" != "$expected_url" \
    || -z "$enclosure_signature" \
    || "$minimum_system_version" != "14.4" ]]; then
    echo "Invalid appcast metadata for $architecture." >&2
    exit 1
fi
"$sparkle_tools/sign_update" \
    --verify \
    --ed-key-file "$sparkle_private_key_file" \
    "$dmg" \
    "$enclosure_signature"
"$sparkle_tools/sign_update" \
    --verify \
    --ed-key-file "$sparkle_private_key_file" \
    "$appcast"

output_parent="$(dirname "$output_root")"
mkdir -p "$output_parent"
output_parent="$(cd "$output_parent" && pwd)"
publish_staging="$(mktemp -d "$output_parent/.justsnap-publish.XXXXXX")"
/usr/bin/ditto \
    "$staging_root/dmgs/JustSnap-$version-mac-$architecture.dmg" \
    "$publish_staging/JustSnap-$version-mac-$architecture.dmg"
/usr/bin/ditto \
    "$staging_root/appcasts/$architecture/appcast-$architecture.xml" \
    "$publish_staging/appcast-$architecture.xml"
/bin/mv "$publish_staging" "$output_root"
publish_staging=""

echo "Formal macOS release artifacts verified in $output_root"

# The website's screenshots and icon go to the website repository as a pull request (aloong-planet-home
# app-sites::REQ-004/AC-01). The step comes after the artifacts are in place and does not fail the release; it runs on
# its own (docs/ops/site-assets.md), and a run that did not finish is repeated that way. A CI runner, which sets CI,
# only verifies the release and does not open it.
if [[ "${CI:-}" == "true" ]]; then
    echo "Not opening the website's asset pull request from a CI runner; run it on the maintainer's Mac: node Scripts/site-assets.mjs"
elif ! node "$project_root/Scripts/site-assets.mjs"; then
    echo "WARNING: the release artifacts are in place in $output_root, but the website's asset pull request was not opened. Run it alone: node Scripts/site-assets.mjs" >&2
fi
