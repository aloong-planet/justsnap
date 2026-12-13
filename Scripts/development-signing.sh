#!/bin/bash
# Sourced, not run. Signing for development builds (ADR-0023): an ad-hoc signature's designated requirement is its
# code hash, which changes with every build, so macOS treats each rebuilt JustSnap Dev as a new app and its Screen
# Recording permission stops applying. A certificate signature's requirement names the identifier and the certificate
# instead, so the permission carries over from one build to the next.

# development_signing_identity < <`security find-identity -v -p codesigning` output>
# Prints the identity to sign a development build with: MACOS_DEVELOPMENT_SIGNING_IDENTITY when set, otherwise the one
# Apple Development identity in the listing, otherwise `-` (ad-hoc, with a warning: a machine without one, such as
# CI, still builds). Returns 64 when the listing holds more than one Apple Development identity.
development_signing_identity() {
    if [[ -n "${MACOS_DEVELOPMENT_SIGNING_IDENTITY:-}" ]]; then
        printf '%s\n' "$MACOS_DEVELOPMENT_SIGNING_IDENTITY"
        return 0
    fi
    local identities=()
    local line
    while IFS= read -r line; do
        if [[ "$line" =~ ^[[:space:]]*[0-9]+\)\ [0-9A-F]{40}\ \"(Apple Development: .*)\"$ ]]; then
            identities+=("${BASH_REMATCH[1]}")
        fi
    done
    case "${#identities[@]}" in
        0)
            echo "warning: no Apple Development signing identity; the development app is ad-hoc signed, so macOS asks for Screen Recording permission again after each install" >&2
            printf '%s\n' -
            ;;
        1)
            printf '%s\n' "${identities[0]}"
            ;;
        *)
            echo "More than one Apple Development signing identity; set MACOS_DEVELOPMENT_SIGNING_IDENTITY to the one to use" >&2
            return 64
            ;;
    esac
}

# sign_development_app <app> <identity>
# Signs the built app again with the identity, keeping the entitlements build-macos-app.sh gave it. Sparkle's helpers
# are signed first and the app last, without --deep, as build-macos-app.sh does.
sign_development_app() {
    local app="$1"
    local identity="$2"
    [[ "$identity" == - ]] && return 0
    local entitlements
    entitlements="$(mktemp "${TMPDIR:-/tmp}/justsnap-development-entitlements.XXXXXX")"
    /usr/bin/codesign -d --xml --entitlements :- "$app" > "$entitlements" 2>/dev/null
    local framework="$app/Contents/Frameworks/Sparkle.framework"
    local sparkle="$framework/Versions/Current"
    local signable
    for signable in \
        "$sparkle/XPCServices/Downloader.xpc" \
        "$sparkle/XPCServices/Installer.xpc" \
        "$sparkle/Updater.app" \
        "$sparkle/Autoupdate" \
        "$framework"; do
        /usr/bin/codesign \
            --force \
            --options runtime \
            --timestamp=none \
            --preserve-metadata=identifier,entitlements,requirements \
            --sign "$identity" \
            "$signable" || { rm -f "$entitlements"; return 1; }
    done
    /usr/bin/codesign \
        --force \
        --options runtime \
        --timestamp=none \
        --entitlements "$entitlements" \
        --sign "$identity" \
        "$app" || { rm -f "$entitlements"; return 1; }
    rm -f "$entitlements"
    /usr/bin/codesign --verify --deep --strict --verbose=2 "$app"
}
