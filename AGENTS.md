# CueGlass Agent and Maintainer Guide

This file keeps build instructions and implementation context out of the user-facing README. Before changing application behavior, read the relevant architecture decision and check [current implementation evidence](docs/IMPLEMENTATION_STATUS.md) and the [manual test plan](docs/MANUAL_TEST_PLAN.md).

## Project map

- The product is CueGlass. The built application is `CueGlass.app` with executable `CueGlass`; the Xcode project, scheme, Swift module, local bundle identifier, and `.cueflow` extension retain the internal CueFlow names. The `.cueflow` document type identifier is `io.gamov.cueglass.script` (ADR 0017).
- `CueFlow/` contains the AppKit document, editor, playback, presentation, and storage layers.
- `Packages/CueFlowCore/` contains Foundation-only document, command, and timeline contracts.
- `CueFlowTests/` contains native AppKit integration tests; the core package has its own Swift Testing suite.
- `project.yml` is the XcodeGen project specification. The generated `CueFlow.xcodeproj` and shared scheme are committed; regenerating them is not needed for an ordinary build.
- `docs/adr/` records accepted architecture decisions. Add a new ADR when a change alters a documented contract rather than rewriting the earlier decision.
- `.beans/` tracks implementation and acceptance work. Keep the relevant Bean current, and do not mark the MVP milestone complete while its accepted verification gates remain open.

## Build and verify

The native app requires Apple's Xcode command-line toolchain, macOS SDK, and AppKit. The Foundation-only core can also be tested with Swift Package Manager. No Xcode GUI interaction is needed for these commands.

Build the local app and run it:

```sh
xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration DebugLocal \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/Xcode build
open .build/Xcode/Build/Products/DebugLocal/CueGlass.app
```

Run core and native tests:

```sh
swift test --package-path Packages/CueFlowCore --scratch-path .build/core
TEST_RUNNER_CUEFLOW_EPHEMERAL=1 CUEFLOW_EPHEMERAL=1 xcodebuild \
  -project CueFlow.xcodeproj -scheme CueFlow -configuration DebugLocal \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/Xcode \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

Other project checks:

```sh
scripts/test-app.sh
xcrun swift-format lint --strict --recursive CueFlow Packages/CueFlowCore/Sources \
  Packages/CueFlowCore/Tests CueFlowTests scripts/make-fixtures.swift \
  Packages/CueFlowCore/Package.swift
beans check --json
swift scripts/make-fixtures.swift
```

`scripts/test-app.sh` is an optional direct-runner cross-check. Fixture generation is useful when intentionally refreshing the synthetic files; do not run it as a routine test because it writes generated data into `.build/fixtures/` by default. Pass an explicit path only when you intend to write elsewhere.

## Implementation contracts

- `NSDocument` owns document lifecycle, coordinated saving, autosave, Versions, and change tracking. Authored RTF and source revisions remain separate from derived presentation styling.
- A playing take uses an immutable source snapshot. Reloading newer document content is explicit and paused; a failed reload retains the existing take. Rejected or unsupported disk revisions must not be overwritten silently, and Save a Copy remains the recovery path.
- Lines per minute is the saved pace contract. Font and line-height changes preserve the nominal pace and guide position. The effective pace may be limited by actual layout, with that limit shown to the user.
- Preview, selected-display output, and floating presentation share one logical viewport. At most one presentation surface is active. Surface changes preserve the guide anchor and prior play state when preparation succeeds.
- App-local keyboard commands must preserve normal editing in text fields. Do not add a global event monitor. Keep presentation timing and playback position out of document saves.
- Display callbacks must not read files, rebuild attributed strings, or dirty a document. Host-time timeline and TextKit 2 fragment layout are the playback/rendering sources of truth.
- `DebugLocal` and `ReleaseLocal` are local configurations without integrated iCloud entitlements. The source contains iCloud storage integration, and `ReleaseAppStore` requests the proposed `iCloud.io.gamov.cueglass` container (ADR 0018); the initial MVP makes no cross-Mac sync claim. Account setup, signing, cloud conflict/offline behavior, and two-Mac verification belong to the follow-up milestone.

For the full ownership and timing model, see [Architecture](docs/ARCHITECTURE.md) and [ADRs 0001–0014](docs/adr/README.md). For file limits, supported imports, interface requirements, and open manual gates, use the [implementation status](docs/IMPLEMENTATION_STATUS.md) and [manual test plan](docs/MANUAL_TEST_PLAN.md) as the current source of truth.

## CI and release notes

`.github/workflows/macos-release.yml` runs the core/native tests, strict Swift formatting, and a universal arm64/x86_64 release build on pull requests and branch pushes. CI only builds and tests; GitHub publishes no binaries, releases, or ZIPs, and pushing a tag triggers nothing. Signed builds are sold on the Mac App Store, the source is free under MIT, and until that Mac App Store build exists, install is from source (ADR 0014). Never describe an unsigned build as signed or notarized, and do not add Gatekeeper bypass instructions. Store distribution, validation and upload need the Apple Developer account work. A locally signed package has been built (OBSERVED, not validated). A separate notarization is the Developer ID path and is not part of the Mac App Store path.

### Provisional App Store configuration (ADR 0016)

PROVISIONAL: the entitlement set is the proposed ADR 0015 sandbox set plus the ADR 0018 iCloud Documents proposal, and `device.microphone` stays unsettled until the owner runs the hardware rows. The `ReleaseAppStore` configuration (`Configuration/AppStore.xcconfig`, `CueFlow/Resources/CueFlow-AppStore.entitlements`) uses bundle identifier `io.gamov.cueglass` and Team ID `3ZMBGR95M8` (an identifier, not a secret). `ReleaseAppStore` uses `Configuration/Info-AppStore.plist` with a literal `NSUbiquitousContainers` key; Local builds keep their own unconfigured plist. The owner must register the proposed container, associate it with iCloud Documents on the app ID, and regenerate/install the App Store provisioning profile. Until then `mac beta` will fail at export with the old profile (archive signing may fail earlier). No signed iCloud build, two-Mac or conflict evidence exists; owner/hardware bean `cueglass-ykl0` stays open. Check it unsigned:

```sh
scripts/test-app-store-config.sh
```

The script also invokes `scripts/check-icloud-config.sh app-store|local BUILT_INFO_PLIST ENTITLEMENTS`: it checks the built App Store plist and selected entitlement input against literal `iCloud.io.gamov.cueglass` / `CloudDocuments`, then builds both Local configurations and checks their empty identifier, absent container dictionary and absent iCloud entitlements. Unsigned builds have no embedded entitlements; this is not signature or provisioning validation. `scripts/test-icloud-config.sh` exercises historical files, reverted keys, wrong values/types, literal versus variable dictionary keys, Local contamination and query failures through that checker's CLI. Exit 1 means mismatch; exit 2 means malformed/missing input or a failed query; both fail the harness.

The same script also runs `scripts/check-document-type-identifiers.sh PLIST...` (plutil only; exit 1 when a `LSItemContentTypes` or `UTTypeIdentifier` value starts with `com.example.`, exit 2 for a missing or malformed plist) on the configuration's Info.plist, the committed `Configuration` plists, the built Info.plist and the historical `87186a7` Info.plist, which it must reject (ADR 0017). It runs `scripts/check-document-type-ranks.sh PLIST...` (plutil only; exit 1 when a `CFBundleDocumentTypes` entry has no `LSHandlerRank` that is a string exactly equal to Owner, Default, Alternate or None, App Store Connect warning ITMS-90788; exit 2 for a missing or malformed plist or a failed plutil query, which never counts as an absent key) on the built Info.plist, the configuration's Info.plist and the committed `Configuration` plists, rejects the rankless `d8bc97b` Info.plist, multiline, trailing-newline and dictionary ranks, requires exit 2 when a wrapper makes a `plutil -type` query fail, and asserts that the built app ranks CueGlass Script `Owner` and Text Import `Alternate`. It also runs `scripts/check-fastfile-shared-values.rb` and `scripts/check-fastfile-manual-signing.rb` through `bundle exec` (offline, credential-free, needs the `vendor/bundle` install below). The first fails when `fastlane/Fastfile` references a `SharedValues` constant the pinned fastlane does not define. The second rejects a Fastfile when `mac build` drops the `provisioningProfiles` entry (a commented-out entry counts as dropped), comments out the `export_options` lines, sets that value to nil or an empty string, calls `app_store_provisioning_profile_name` after that helper is deleted, leaves that helper without a reference to `DEFAULT_APP_STORE_PROVISIONING_PROFILE` (a comment that only names the constant does not count), sets that constant to an empty string, comments out `app_store_connect_credentials` in `mac beta`, or calls `app_store_connect_api_key`. Comments do not count. It accepts `fastlane/Fastfile` when that lane uses manual signing and both certificate names, the `provisioningProfiles` value for `io.gamov.cueglass` is the call `app_store_provisioning_profile_name` or a non-empty string, the Fastfile defines that helper and the helper references the non-empty constant `DEFAULT_APP_STORE_PROVISIONING_PROFILE`, and that lane does not read App Store Connect variables. A marker word inside a comment, and a `#` inside a string literal, do not change that result. When rbenv shims are installed, `rbenv exec bash` exits 127, so run this script with the Ruby 3.2.2 bin directory first on `PATH`: `PATH="$(rbenv prefix)/bin:$PATH" bash scripts/test-app-store-config.sh` from the repository root.

fastlane (Bundler, pinned in `Gemfile`) holds the App Store lanes. This repo's Gemfile requires Ruby 3.2.2 or newer (`.ruby-version` pins 3.2.2). When rbenv shims are installed, run Bundler through `rbenv exec` so the Ruby is the one in `.ruby-version`. Install fastlane into the gitignored `vendor/bundle` with `bundle config set --local path vendor/bundle && bundle install`; installing Ruby or fastlane machine-wide needs the owner's yes. List the lanes with `bundle exec fastlane lanes`. fastlane loads a gitignored `.env` by itself. `mac build` reads no App Store Connect API key. It exports with manual signing: the certificate names are constants in `fastlane/Fastfile`, and the profile name is `APP_STORE_PROVISIONING_PROFILE` or the constant `DEFAULT_APP_STORE_PROVISIONING_PROFILE` in `fastlane/Fastfile` (`.env.example` only documents that default). `mac beta` and `mac release` still read the three API key variables in `.env.example`. `mac beta` also sets the build's TestFlight What to Test from `fastlane/testflight/what-to-test.txt`: rewrite it for every build, with first line `build: N` matching `CURRENT_PROJECT_VERSION`, or the lane stops before archiving (`scripts/test-what-to-test.rb` covers the check). The minimum role needed for upload is unconfirmed. OBSERVED on the owner's Mac: the previous cloud-signing export failed, and a one-off manual export produced a signed package. The committed manual-signing `mac build` lane is OBSERVED 2026-11-28: it exited 0 and wrote a locally signed package, and it used no App Store Connect key. The one-off package and the committed-lane `mac build` package are not validated, reviewed, or notarized. OBSERVED 2026-12-06: `mac beta` exited 0 and uploaded the package to App Store Connect (ADR 0016 Observed (g)); that the build finished processing or appears in TestFlight is NOT confirmed. `mac release` is NOT RUN. A separate notarization is the Developer ID path and is not a step of `mac build` or `mac release`. Never commit a key, certificate or profile.
