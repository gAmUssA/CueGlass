---
# cueglass-h2tz
title: Set up fastlane for the Mac App Store build
status: in-progress
type: task
priority: high
created_at: 2026-11-03T03:47:52Z
updated_at: 2026-11-28T19:20:35Z
parent: cueglass-gzi5
blocked_by:
    - cueglass-sx4d
---

Landed (ADR 0016): a Gemfile and lock (Bundler) with fastlane, Dependabot for bundler, and a Fastfile with three lanes (build via gym, beta, release via deliver). `mac build` exports with manual signing options and reads no App Store Connect API key. `mac beta` and `mac release` still require the key. Open: those two lanes against a real key (NOT RUN), and whether to adopt match (`match` is not used). Stated new dependency: fastlane; stdlib alternative xcodebuild plus notarytool scripts rejected because deliver handles metadata and screenshots. Installing Ruby or fastlane on a machine needs the owner's yes.

- [x] Gemfile, lock, Dependabot
- [x] Fastfile lanes: build, beta (TestFlight), release
- [x] Document secrets in .env.example, none committed
- [x] mac build manual export options (Apple Distribution, 3rd Party Mac Developer Installer, provisioning profile). The lane reads no App Store Connect API key.
- [x] Record the owner's first signed package (OBSERVED, not validated): a one-off manual export wrote fastlane/build/CueGlass.pkg, signed by 3rd Party Mac Developer Installer: Viktor Gamov (3ZMBGR95M8). Not uploaded and not reviewed. The mac build lane with these options is NOT RUN.
- [ ] Run mac beta and mac release against real App Store Connect credentials (owner-only, NOT RUN)
- [ ] Decide whether to adopt match. mac build uses manual export options; match is not used.
- [ ] Add listing metadata and screenshots, then drop skip_metadata and skip_screenshots from the release lane

## Progress (2026-11-03)

fastlane 2.241.2 is pinned with a committed lock; `bundle exec fastlane lanes` lists build, beta and release (OBSERVED). Before manual export options, `mac build` without credentials stopped naming the missing variables (OBSERVED).

## Progress (2026-11-28)

`mac build` passes manual export options and does not read the App Store Connect API key variables. On Ruby 3.2.2, `bundle exec fastlane lanes` lists the three lanes (OBSERVED in this change). With no API key in the environment, `mac beta` stops before the archive and names the missing variables (OBSERVED in this change). The `mac build` lane itself was not run (NOT RUN). OBSERVED on the owner's Mac, not re-run here: the previous cloud-signing export failed (exit 70), and a one-off manual export produced a signed package that is not validated, uploaded, or reviewed. `mac beta` with a real key and `mac release` remain NOT RUN. See ADR 0016 (proposed).
