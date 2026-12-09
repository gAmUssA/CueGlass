---
# cueglass-h2tz
title: Set up fastlane for the Mac App Store build
status: in-progress
type: task
priority: high
created_at: 2026-11-03T03:47:52Z
updated_at: 2026-12-09T00:38:54Z
parent: cueglass-gzi5
blocked_by:
    - cueglass-sx4d
---

Landed (ADR 0016): a Gemfile and lock (Bundler) with fastlane, Dependabot for bundler, and a Fastfile with three lanes (build via gym, beta, release via deliver). `mac build` exports with manual signing options and reads no App Store Connect API key. `mac beta` and `mac release` still require the key. Open: those two lanes against a real key (NOT RUN), and whether to adopt match (`match` is not used). Stated new dependency: fastlane; stdlib alternative xcodebuild plus notarytool scripts rejected because deliver handles metadata and screenshots. Installing Ruby or fastlane on a machine needs the owner's yes.

- [x] Gemfile, lock, Dependabot
- [x] Fastfile lanes: build, beta (TestFlight), release
- [x] Document secrets in .env.example, none committed
- [x] mac build manual export options (Apple Distribution, 3rd Party Mac Developer Installer, provisioning profile). The lane reads no App Store Connect API key.
- [x] Record the owner's first signed package (OBSERVED, not validated): a one-off manual export wrote fastlane/build/CueGlass.pkg, signed by 3rd Party Mac Developer Installer: Viktor Gamov (3ZMBGR95M8). Not uploaded and not reviewed.
- [x] Run mac build on the owner's Mac (OBSERVED 2026-11-28, exit 0, signed pkg, not validated or uploaded)
- [x] Run mac beta against the owner's App Store Connect key (OBSERVED 2026-12-06, exit 0, package uploaded; processing in TestFlight not confirmed)
- [ ] Run mac release against real App Store Connect credentials (owner-only, NOT RUN)
- [ ] Decide whether to adopt match. mac build uses manual export options; match is not used.
- [ ] Add listing metadata and screenshots, then drop skip_metadata and skip_screenshots from the release lane

## Progress (2026-11-03)

fastlane 2.241.2 is pinned with a committed lock; `bundle exec fastlane lanes` lists build, beta and release (OBSERVED). Before manual export options, `mac build` without credentials stopped naming the missing variables (OBSERVED).

## Progress (2026-11-28)

`mac build` passes manual export options and does not read the App Store Connect API key variables. On Ruby 3.2.2, `bundle exec fastlane lanes` lists the three lanes (OBSERVED in this change). With no API key in the environment, `mac beta` stops before the archive and names the missing variables (OBSERVED in this change). When this note was written, the committed `mac build` lane had not yet been run; that run is the later progress note. OBSERVED on the owner's Mac, not re-run here: the previous cloud-signing export failed (exit 70), and a one-off manual export produced a signed package that is not validated, uploaded, or reviewed. `mac beta` with a real key and `mac release` remain NOT RUN. See ADR 0016 (proposed).

## Progress (2026-11-28, committed mac build lane)

OBSERVED, recorded from the lead's run on the owner's Mac and not re-run in this change. On 2026-11-28 the committed lane `bundle exec fastlane mac build` ran from the shared checkout at main a8af03c (Xcode 27.1 build 27A9275, Ruby 3.2.2 via rbenv, fastlane 2.241.2). The owner's Apple Distribution and installer certificates and the Mac App Store profile named CueGlass Mac App Store were installed, and the owner's keychain approvals for the certificate keys were already given. The lane exited 0 and wrote fastlane/build/CueGlass.pkg (4,885,456 bytes). `pkgutil --check-signature` showed it signed by 3rd Party Mac Developer Installer: Viktor Gamov (3ZMBGR95M8), certificate expiring 2027-11-28. The run used no App Store Connect key. This run is the committed lane, not the earlier one-off `fastlane run build_mac_app`. The package is not validated, uploaded, reviewed, or notarized.

OBSERVED 2026-12-06, recorded from the lead's runs on the owner's Mac. `bundle exec fastlane mac beta` ran from the shared checkout three times. (1) Before the app record existed: the package built and was signed, then `upload_to_testflight` stopped with "Couldn't find app 'io.gamov.cueglass'". (2) After the owner created the App Store Connect app record (macOS, bundle id `io.gamov.cueglass`, name "CueGlass: Teleprompter for Mac", SKU `cueglass-mac`; the name "CueGlass" was already taken): the upload reached App Store Connect and was rejected with error 90847, because the `.cueflow` document type used a `com.example.` identifier (fixed by ADR 0017, PR 25). (3) At main `bad7f70`: exit 0 with "Successfully uploaded package to App Store Connect". The lane skips waiting for build processing, so processing, TestFlight availability, validation results from Apple's later checks, and review are NOT confirmed. The owner's App Store Connect API key authenticated and the upload was accepted; that shows this key is enough to upload, not which role is the minimum.

NOT RUN: mac release, confirmation that the build processed and appears in TestFlight, and review. Notarization is not a step of this path. The minimum App Store Connect role needed for upload is unconfirmed.

## Update (2026-12-08)

Build processing and TestFlight availability are now confirmed for later builds: build 6 processed VALID and Apple approved it for beta testing. Earlier 'processing not confirmed' lines are historical.
