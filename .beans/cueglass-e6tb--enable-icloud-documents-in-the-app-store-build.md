---
# cueglass-e6tb
title: Enable iCloud Documents in the App Store build
status: completed
type: task
priority: normal
created_at: 2026-12-07T02:40:21Z
updated_at: 2026-12-09T01:05:13Z
parent: cueglass-ffq6
---

Configure the proposed iCloud.io.gamov.cueglass container for ReleaseAppStore; no sync claim.

- [x] Configure isolated App Store plist and entitlements
- [x] Add fail-closed guards and regression cases
- [x] Record ADR, docs, signing review and owner portal steps
- [x] Run required verification and commit candidate
- [x] Independent team review and owner acceptance

## Implementation evidence

ReleaseAppStore selects a dedicated plist and the proposed literal container entitlements; Local configurations stay unconfigured. XcodeGen 2.46.0 regenerated the committed project. The unsigned configuration harness passes App Store/DebugLocal/ReleaseLocal checks plus independent removal, shape, historical and no-verdict cases. Review found that the initial entitlement wrong-value/newline fixtures exercised array count instead of element values; see the fix-round evidence below. Temporarily reverting the container setting, plist selection and entitlement set makes the normal build harness fail; restored inputs pass. Core: 114 tests pass. ShellCheck, strict Swift formatting, changed plist/entitlement lint and Beans validation pass. No Swift or Fastfile code changes; no fastlane lanes or credentials accessed.

Remains in-progress for independent team review and owner acceptance. Portal registration/profile regeneration and signed/two-Mac/conflict verification remain with cueglass-ykl0; no sync claim.

## Review fix round 1

The reviewer found that plutil array-element replacement inserted a second item, so the prior wrong-value/newline coverage claim did not establish element-value rejection. Correct that evidence in this round.

- [x] Replace whole arrays and require element-value diagnostics without filename matches
- [x] Guard both script entry points and verify sourcing
- [x] Apply documentation advisories 5, 6, 7 and file parity follow-up 4
- [x] Demonstrate that the value-check mutant fails the harness; rerun required checks and commit

Fix-round evidence: all six entitlement wrong-value/newline fixtures are singleton arrays and the real checker rejects each at the element .0 comparison. A scratch checker with that comparison removed accepts each fixture, and the corrected full regression harness rejects the mutant (exit 1, expected .0 diagnostic but got exit 0). Real harness passes. Both scripts can be sourced with no arguments without executing main. A key appearing only in a diagnostic filename cannot satisfy the reason check. Full unsigned App Store/Local configuration checks, 114 core tests, strict Swift formatting, ShellCheck, plist lint and Beans checks pass. Plist-parity follow-up cueglass-71h3 remains todo under cueglass-ffq6; automatic archive signing is unchanged. Independent acceptance remains unchecked.

## Summary of Changes

iCloud Documents is configured for ReleaseAppStore (PR #32, independent review approved in round 2). The owner reported on 2026-12-08 that iCloud works. Two-Mac and conflict verification stay in cueglass-ykl0.
