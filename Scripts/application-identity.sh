#!/bin/bash
# Sourced, not run. The application identity of each kind of build: `release` is the direct-distribution identity
# (ADR-0005) and `development` is the development builds' own (ADR-0023). Distribution/Info.plist and
# Distribution/JustSnap.entitlements carry the release identity; a development build is stamped from them.

# Sets bundle_identifier and application_name for an identity, or returns 64 for an unknown one.
application_identity() {
    case "$1" in
        release)
            bundle_identifier=com.loong.justsnap
            application_name=JustSnap
            ;;
        development)
            bundle_identifier=com.loong.justsnap.dev
            application_name="JustSnap Dev"
            ;;
        *)
            echo "Unsupported application identity: $1" >&2
            return 64
            ;;
    esac
}

# stamp_application_identity <identity> <info-plist> <output-entitlements>
# Writes the app's entitlements for the identity and puts the identity into an app's Info.plist copied from
# Distribution/Info.plist. A release build keeps both files exactly as Distribution has them. A development build
# gets its own identifier and name, and the identifier-derived entitlements (Sparkle's two mach-lookup names and the
# shared-preference domain) follow it, so every other key stays the same as the release build's.
stamp_application_identity() {
    local identity="$1"
    local info="$2"
    local output_entitlements="$3"
    local stamp_root
    stamp_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    application_identity "$identity" || return
    cp "$stamp_root/Distribution/JustSnap.entitlements" "$output_entitlements"
    if [[ "$identity" == release ]]; then
        return 0
    fi
    /usr/libexec/PlistBuddy \
        -c "Set :CFBundleIdentifier $bundle_identifier" \
        -c "Set :CFBundleName $application_name" \
        -c "Set :CFBundleDisplayName $application_name" \
        "$info"
    /usr/libexec/PlistBuddy \
        -c "Set :com.apple.security.temporary-exception.mach-lookup.global-name:0 $bundle_identifier-spki" \
        -c "Set :com.apple.security.temporary-exception.mach-lookup.global-name:1 $bundle_identifier-spks" \
        -c "Set :com.apple.security.temporary-exception.shared-preference.read-write:0 $bundle_identifier" \
        "$output_entitlements"
}
