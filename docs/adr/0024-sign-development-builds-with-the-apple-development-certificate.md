# ADR-0024: Sign development builds with the Apple Development certificate

- Status: Accepted (2026-12-13)

## Context

Development builds carry their own identity (ADR-0023) and are rebuilt and reinstalled often on the developer's Mac, where macOS keys their Screen Recording permission to the designated requirement of their code signature. Release builds alone are Developer ID signed with a provisioning profile (ADR-0005, ADR-0007). The development package also runs on machines with no signing certificate, such as CI.

## Options

1. **Sign development builds with the developer's Apple Development certificate, ad-hoc on a machine without one**
2. Sign development builds ad-hoc — rejected: an ad-hoc signature's designated requirement is its code hash, so macOS treats every rebuild as a new app and its Screen Recording permission stops applying after each install.
3. Sign development builds with the Developer ID certificate — rejected: Developer ID signing stays with the release identity, and the Apple Development certificate is the one meant for builds made to develop with.
4. Fail a development build that finds no Apple Development certificate — rejected: CI builds the development package with no certificate, and an ad-hoc build is still usable for development.

## Decision

We adopt **option 1**. The development package signs the app and the DMG with the identity named by `MACOS_DEVELOPMENT_SIGNING_IDENTITY`, or else with the one Apple Development identity in the keychain, with the hardened runtime and without a timestamp; with none it signs ad-hoc and warns, and with more than one it stops until the variable names one. It embeds no provisioning profile.

## Consequences

- Positive: a development build's designated requirement names its identifier and the certificate, so its Screen Recording permission carries over from one build to the next.
- Negative: a development build made without an Apple Development certificate is ad-hoc signed, and macOS asks for its Screen Recording permission again after each install; the build warns, and nothing else reports it.
- Negative: the Apple Development certificate expires every year; until it is renewed, the build finds no identity and falls back to ad-hoc with the warning.
- Negative: not yet verified: that a development build, which has no provisioning profile, can keep a key in the Data Protection Keychain.
- Neutral: the release build's signing, profile and notarization are unchanged.

## Sources

- The user's instruction of 2026-12-13 to sign development builds with the developer's certificate; the choice of the Apple Development certificate was made under the standing authorization to decide.
- Ad-hoc designated requirement: `codesign -d -r-` on an ad-hoc JustSnap Dev 0.3.2 prints `designated => cdhash H"…"`; the Screen Recording grant given to the previous build did not apply after reinstalling, macOS 27.2, 2026-12-13.
- Certificate validity: the Apple Development certificate in this Mac's keychain is valid from 2026-07-27 to 2027-07-27 (`openssl x509 -noout -startdate -enddate`).
- [ADR-0023: Give development builds their own application identity](0023-give-development-builds-their-own-application-identity.md)
- [ADR-0005: Fix the direct-distribution application identity](0005-stable-direct-distribution-application-identity.md)
