---
# cueglass-24t4
title: Small follow-ups from the signing reviews (sg1)
status: in-progress
type: task
priority: low
created_at: 2026-11-03T19:39:58Z
updated_at: 2026-11-28T19:48:26Z
parent: cueglass-gzi5
---

Deferred advisories from the independent reviews of PR 21 (ADR 0016).

- [x] Gemfile ruby constraint allows 3.2.2 and later (`ruby ">= 3.2.2"`). `.ruby-version` is 3.2.2. `Gemfile.lock` from `bundle install` on Ruby 3.2.2 resolves excon 1.6.0, rbs 4.1.3 and bundler 4.0.20 (OBSERVED in this change).
- [ ] scripts/test-app-store-config.sh: the ITSAppUsesNonExemptEncryption rejection prints expected 'false', got '' because the plutil error is swallowed; say the key is missing (tester advisory).
- [ ] pili title still says notarization although the App Store path needs none; the Developer ID acceptance lines are why. Decide whether to split a separate direct-download bean (reviewer open question).
- [ ] Hardware rows from ADR 0015 still decide device.microphone; the AppStore entitlements file stays provisional until then.
- [ ] fastlane 2.241.2 on Ruby 3.2.2 warns that support for Ruby 3.2.2 is going away and that fastlane will soon require Ruby 3.3.0 or newer (OBSERVED: `bundle exec fastlane lanes` in this change). Not bumped here. fastlane 2.242.0 is a separate Dependabot change.
- [ ] `mac build` `export_options` still use string keys. Gym reads symbol keys (`hash[:provisioningProfiles]`, `hash[:installerSigningCertificate]`) in `gym/lib/gym/generators/package_command_generator_xcode7.rb` and `gym/lib/gym/detect_values.rb`. INFERRED: when gym auto-detects an installer certificate, the export plist can carry `installerSigningCertificate` twice. The owner's one-off string-key export exited 0. How xcodebuild treats a duplicate key is NOT RUN. The first real `mac build` lane run decides. Do not switch the Fastfile to symbol keys until that run.
