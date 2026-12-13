# ADR-0023: Give development builds their own application identity

- Status: Accepted (2026-12-13)

## Context

Development builds are installed and run on the same Mac as the user's release install. macOS keys the sandbox container, preferences, Keychain access, Screen Recording permission, login item and Sparkle's helper names to the Bundle Identifier, so a development build under the release identity replaces the release app when installed and reads and rewrites the release app's data, credentials and permissions. Release builds must keep the identity ADR-0005 fixes.

## Options

1. **Development builds carry their own identity: Bundle Identifier `com.loong.justsnap.dev`, name `JustSnap Dev`, installed as `JustSnap Dev.app`, with the identifier-derived entitlements following it**
2. Keep the release identity and install development builds at another path — rejected: the container, preferences, Keychain, permissions and login item are keyed by the Bundle Identifier, so nothing would be separated.
3. Keep development builds on the release identity, as before — rejected: every development install keeps disturbing the user's release app, its data, credentials and permissions.
4. Give development builds their own managed screenshot folder as well — rejected: it needs a build-flavour branch inside the app, and the two apps can already share the folder safely.

## Decision

We adopt **option 1**. Every app build is made under exactly one of two identities. The release identity is ADR-0005's: `com.loong.justsnap`, named `JustSnap`; of the app builds, only release builds carry it, and only they are Developer ID signed. The development identity is `com.loong.justsnap.dev`, named `JustSnap Dev`; the `local` profile's app and DMG carry it, signed as ADR-0024 decides, and the app is installed as `/Applications/JustSnap Dev.app`.

The files under `Distribution/` hold the release identity, and a development build is made from them: it differs only in its Bundle Identifier, its name, Sparkle's two mach-lookup names and the shared-preference domain, which all follow its identifier. The app itself has no build-flavour branch: both identities run the same code, and both keep managed screenshots in the same Pictures folder.

## Consequences

- Positive: installing a development build never replaces `/Applications/JustSnap.app`, and the development app has its own container, history, preferences, Screen Recording permission and login item, so it does not change the release app's settings or Provider configuration.
- Negative: a development build starts empty: the developer configures its Providers and grants it Screen Recording separately from the release app.
- Negative: the two apps are different applications, so both run at once as primary instances (ADR-0009 excludes only within an identity), and both register the same default global shortcuts.
- Negative: a global shortcut is held exclusively by whichever app registers it first, and the other app shows it as conflicting, so one press never triggers both; which app holds it after a login depends on the order they start in.
- Negative: the development app turns its login item on by default like the release app, so after a login both start unless the developer turns it off.
- Negative: not yet verified: that the two apps cannot read each other's Keychain items, which share the service name compiled into the app, and that a development build, which has no provisioning profile, can keep a key in the Data Protection Keychain at all.
- Negative: the development app's interface still calls the app JustSnap, including the steps that tell the user where to find it in System Settings, which lists it as JustSnap Dev.
- Neutral: both apps write managed screenshots into the same Pictures folder; each deletes only the files its own history owns.

## Sources

- The decision of 2026-12-12 under the user's standing authorization to decide (2026-11-25), recorded in the requirements alignment record (`docs/.workings/dev-identity-and-model-memory/alignment.md`, not committed); not confirmed by the user in person.
- Shortcut exclusivity: registering with `kEventHotKeyExclusive` a combination that another running app holds returns `eventHotKeyExistsErr` (-9878), which the app reports as a conflict; macOS 27.2, release app 0.3.0 beside a development build, 2026-12-12.
- [ADR-0005: Fix the direct-distribution application identity](0005-stable-direct-distribution-application-identity.md)
- [ADR-0009: Allow one primary application instance per user](0009-single-primary-instance-per-user.md)
- [ADR-0024: Sign development builds with the Apple Development certificate](0024-sign-development-builds-with-the-apple-development-certificate.md)
