#!/bin/bash

set -euo pipefail

version="${VERSION:-0.1.0}"
build_version="${BUILD_VERSION:-1}"
feed_base_url="${APPCAST_BASE_URL:-https://development.invalid/justsnap}"
sparkle_public_key="${SPARKLE_PUBLIC_ED_KEY:-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=}"
project_root="$(cd "$(dirname "$0")/.." && pwd)"
output_root="${OUTPUT_ROOT:-$project_root/release/$version-development}"
# Development builds carry their own application identity, so installing one never replaces or shares the data of
# the release app (ADR-0023).
identity=development
# shellcheck source=Scripts/application-identity.sh
source "$project_root/Scripts/application-identity.sh"
application_identity "$identity"
# shellcheck source=Scripts/development-signing.sh
source "$project_root/Scripts/development-signing.sh"
# Chosen before the build, so a keychain with two Apple Development identities stops it at once. A machine whose
# keychain cannot be listed is treated as one without an identity, so it still builds, ad-hoc.
signing_identity="$({ /usr/bin/security find-identity -v -p codesigning 2>/dev/null || true; } | development_signing_identity)"

mkdir -p "$output_root"

architecture=arm64
feed_url="$feed_base_url/appcast-$architecture.xml"
app="$output_root/$architecture/$application_name.app"
"$project_root/Scripts/build-macos-app.sh" \
    "$architecture" \
    "$version" \
    "$build_version" \
    "$feed_url" \
    "$sparkle_public_key" \
    "$app" \
    "$identity"
sign_development_app "$app" "$signing_identity"
"$project_root/Scripts/verify-macos-app.sh" \
    "$app" \
    "$architecture" \
    "$version" \
    "$build_version" \
    "$feed_url" \
    "$sparkle_public_key" \
    "$identity"

staging="$(mktemp -d "${TMPDIR:-/tmp}/justsnap-dmg.XXXXXX")"
cleanup_staging() {
    rm -rf "$staging"
}
trap cleanup_staging EXIT
/usr/bin/ditto "$app" "$staging/$application_name.app"
ln -s /Applications "$staging/Applications"
dmg="$output_root/${application_name// /-}-$version-mac-$architecture.dmg"
rm -f "$dmg"
/usr/bin/hdiutil create \
    -quiet \
    -fs HFS+ \
    -format UDZO \
    -volname "$application_name" \
    -srcfolder "$staging" \
    "$dmg"
cleanup_staging
trap - EXIT
/usr/bin/codesign --force --timestamp=none --sign "$signing_identity" "$dmg"
/usr/bin/hdiutil verify "$dmg"

echo "Development DMGs created in $output_root"
