---
# cueglass-24t4
title: Small follow-ups from the signing reviews (sg1)
status: in-progress
type: task
priority: low
created_at: 2026-11-03T19:39:58Z
updated_at: 2026-12-09T00:38:54Z
parent: cueglass-gzi5
---

Deferred advisories from the independent reviews of PR 21 (ADR 0016).

- [x] Gemfile ruby constraint allows 3.2.2 and later (`ruby ">= 3.2.2"`). `.ruby-version` is 3.2.2. `Gemfile.lock` from `bundle install` on Ruby 3.2.2 resolves excon 1.6.0, rbs 4.1.3 and bundler 4.0.20 (OBSERVED in this change).
- [ ] scripts/test-app-store-config.sh: the ITSAppUsesNonExemptEncryption rejection prints expected 'false', got '' because the plutil error is swallowed; say the key is missing (tester advisory).
- [ ] pili title still says notarization although the App Store path needs none; the Developer ID acceptance lines are why. Decide whether to split a separate direct-download bean (reviewer open question).
- [ ] Hardware rows from ADR 0015 still decide device.microphone; the AppStore entitlements file stays provisional until then.
- [ ] fastlane 2.241.2 on Ruby 3.2.2 warns that support for Ruby 3.2.2 is going away and that fastlane will soon require Ruby 3.3.0 or newer (OBSERVED: `bundle exec fastlane lanes` in this change). Not bumped here. fastlane 2.242.0 is a separate Dependabot change.
- [ ] `mac build` `export_options` still use string keys. Gym reads symbol keys (`hash[:provisioningProfiles]`, `hash[:installerSigningCertificate]`) in `gym/lib/gym/generators/package_command_generator_xcode7.rb` and `gym/lib/gym/detect_values.rb`. INFERRED: when gym auto-detects an installer certificate, the export plist can carry `installerSigningCertificate` twice. The owner's one-off string-key export exited 0. How xcodebuild treats a duplicate key is NOT RUN. The 2026-11-28 committed `mac build` lane run did not record the export plist, so this question stays open. Do not switch the Fastfile to symbol keys until that question is answered.

Deferred advisories from PR 23, plus the 2026-11-28 lane record. The Agents.md item is done. The other items in this list are not.

- [ ] Follow-up from PR 23: tighten the two reject-case reasons in scripts/test-app-store-config.sh to the checker's specific messages ('mac build does not set signingStyle to manual', 'mac build has no provisioningProfiles entry') because the checker's restore line satisfies the current assertions.
- [ ] Follow-up from PR 23: the manual-signing checker is line-oriented text matching, so heredocs, %q and regex literals and =begin/=end blocks are not handled (accidental regressions are covered, deliberate obfuscation is not).
- [x] Follow-up from PR 23: Agents.md CI and release notes said 'Signing requires the later Apple Developer account milestone'. That sentence now says store distribution, validation and upload need the Apple Developer account work, and that a locally signed package has been built (OBSERVED, not validated). The manual-signing mac build lane clause now records that lane as OBSERVED 2026-11-28. mac beta and mac release remain NOT RUN.
- [ ] Follow-up from PR 23: the example environment file ships an uncommented APP_STORE_PROVISIONING_PROFILE line with an unquoted value containing spaces, while the header calls it optional (OBSERVED in .env.example). The advisory says fastlane's dotenv parses that line and a shell source would not (NOT RUN in this change).
- [ ] Follow-up from PR 23: commit 54c69a6's body says 'Ruby 4' (OBSERVED in the message) without evidence of a Ruby 4 run, and the commit is not rewritten. Do not repeat the claim. A Ruby 4 install is NOT RUN.
- [x] Follow-up (done, cueglass-w0k0): fastlane 2.242.0 is the bump in open PR 22, branch dependabot/bundler/fastlane-2.242.0 (OBSERVED). Handle it as its own bump. Check that bump against Ruby 3.2.2 first (NOT RUN here): fastlane warns 3.2 support is going away.
- [ ] Follow-up from the 2026-11-28 lane record: the first real mac beta run (OBSERVED 2026-12-06, upload accepted) shows the owner's key is enough to upload, not which role is the minimum. The minimum role is unconfirmed. This item does not say that Admin or any other role is required.

2026-12-08: the Ruby 3.2.2 warning item is tracked in cueglass-s84y.
