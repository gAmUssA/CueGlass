---
# cueglass-e6tb
title: Enable iCloud Documents in the App Store build
status: in-progress
type: task
priority: normal
created_at: 2026-12-07T02:40:21Z
updated_at: 2026-12-07T02:47:24Z
parent: cueglass-ffq6
---

Configure the proposed iCloud.io.gamov.cueglass container for ReleaseAppStore; no sync claim.

- [x] Configure isolated App Store plist and entitlements
- [x] Add fail-closed guards and regression cases
- [x] Record ADR, docs, signing review and owner portal steps
- [x] Run required verification and commit candidate
- [ ] Independent team review and owner acceptance

## Implementation evidence

ReleaseAppStore selects a dedicated plist and the proposed literal container entitlements; Local configurations stay unconfigured. XcodeGen 2.46.0 regenerated the committed project. The unsigned configuration harness passes App Store/DebugLocal/ReleaseLocal checks plus independent removal, wrong-value/type, historical and no-verdict cases. Temporarily reverting the container setting, plist selection and entitlement set makes the normal build harness fail; restored inputs pass. Core: 114 tests pass. ShellCheck, strict Swift formatting, changed plist/entitlement lint and Beans validation pass. No Swift or Fastfile code changes; no fastlane lanes or credentials accessed.

Remains in-progress for independent team review and owner acceptance. Portal registration/profile regeneration and signed/two-Mac/conflict verification remain with cueglass-ykl0; no sync claim.
