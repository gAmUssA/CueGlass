---
# cueglass-blsv
title: Implement the macOS audit and ship a verified CueGlass TestFlight build
status: completed
type: task
priority: high
created_at: 2026-12-14T12:56:38Z
updated_at: 2026-12-14T15:21:02Z
---

User requested all findings in cueglass-noxv and a TestFlight build for hardware and user trials.

- [x] Verify signing, App Store Connect, version and build baseline.
- [x] Fix and verify B01–B06 with the six linked bug records.
- [x] Implement and verify B07–B13, rehearsal, timing and countdown.
- [x] Implement and verify B14–B21, ownership, shortcuts and presentation.
- [x] Implement and verify B22–B27 and A01–A06, readability, focus, import and layout.
- [x] Validate workflow improvements, long-script preparation and regression matrix.
- [x] Record ADR changes, user docs, version, What to Test and hardware test guidance.
- [x] Run release checks and review the shipped source.
- [x] Upload mac beta, verify processing, notes and testing availability.

The owner authorized TestFlight distribution to Internal, Friends and Public Beta, matching build 6.

B14–16, B21, B25 and B26. Added explicit, confirmed Dock return and a safe stop, pre-exposure disclosure, microphone indicators on both control surfaces and recoverable controls. Verified 116 native operator tests, 62 operator/voice tests, local window flags and simulated speech-state renders. Physical microphone behavior remains a hardware check.

B17–20 and keyboard portions of B23/A04. Unified Present commands, removed duplicate Recents, gated cloud commands, restored native Settings and protected editing shortcuts and Escape. Covered the foreground and background ownership paths, migration, aliases, recorder and tour. A window-close test caught a deferred SwiftUI callback to a released controller. Changed hosted views to use weak references. Full native suite passed 214 tests, core passed 143. The subsequent 22-test operator rerun passed alongside a deliberate failing import regression.

B27. Imports use AppKit draft names and retain a visible Imported indicator until Save. Multiple files open in order and failures appear in the script pane with details. All 37 focused tests passed. The live drop check opened two matching basenames, reported a PDF, suggested Opening remarks 2.cueflow and kept both the running take and original file bytes intact after Save cancellation.

B22 and A05. Use High-Contrast Text applies to derived prompt storage and restores authored colors and highlights without changing layout or file bytes. The editor now corrects invisible highlights in its drawing layer. Contrast includes highlighting, Camera Dock backing and actual floating opacity. After a drawing-only attempt failed to refresh visible fragments, verified immediate light and dark results in real app windows. 45 focused native and 144 core tests passed.

B23, A01–02. Replaced the drawn progress track with a native indicator, grouped clocks with spoken units, labeled speed controls, kept effective limits distinct from estimates, and added transition-only announcements. Fixed the Controls keyboard loop after layout. The live AppKit probe traversed toolbar and panel controls and confirmed accessibility names and roles. 81 focused tests passed. Independent VoiceOver, Full Keyboard Access usage and clicker hardware still need human validation.

B24. Added Focus Mode with a direct Stop Take button, compact inspector and a shorter preview caption. At 1002 points the preview is now 628 points wide. A resize test uncovered a 16-point change under the guide caused by TextKit adopting the scaled clip width. Fixing the logical column preserved the exact source offset and fraction at all tested sizes. Verified in six focused native tests and a separate app-window run including the 980 × 640 layout.

A03 and A06. The floating panel now uses a native close button, a compact percentage slider and the real transport verb. Controls avoid the guide on 320 × 180 and reflected windows. Countdown digits have a dark backing, and About uses the LICENSE attribution. Five focused native tests passed. Disabling app restoration in the probe removed a blocking alert and confirmed the default native red button, mouse events, accessibility press and Escape all pause and return to local preview. Rechecked both floating click-through states and Camera Dock.

Measured an optimized arm64 ReleaseLocal host with testability enabled. With a settled 100,000-word preview the three-run median for Play fell from 480.5 to 2.4 ms for short paragraphs and from 240.5 to 3.7 ms for one paragraph. Reuse requires the same source revision, attributed contents, style and logical size and a finished local measurement. First layout and dense edits remain slower. Added exact Unicode offset and fast Play coverage. 227 native tests passed.

Final operator run. Kept the timed target and Turn Off visible outside the inspector, suggested achievable seconds, avoided duplicate revision messages, and added a line estimate to calibration. Interleaved display updates with multi-file drops after reproducing a stall. Four follow-up app runs kept the same take playing through import and Save cancellation. Autosave during calibration preserved the file bytes. Full suite passed 229 native and 144 core tests. Checked light and dark appearance and guide position with synthetic scripts.

Prepared version 0.3.0 build 7 and its TestFlight notes, changelog, manual presenter trial, audit crosswalk and ADR 0019. Added the app privacy manifest and a packaging check for its declarations. Confirmed the build 6 TestFlight groups and enabled public link from App Store Connect.

Source 157c8a5. Swift 6 strict lint, the 144-test core suite, the 229-test native suite and a separate 229-test direct app-linked run passed. ReleaseLocal contains x86_64 and arm64. The local App Store configuration harness passed with built privacy declarations, iCloud and document checks, Fastfile manual signing checks and TestFlight notes validation. Matched build 6 enrollment for Internal, Friends and Public Beta before invoking mac beta.

The first installer was rejected with 90255 after a restrictive file creation mask. Confined private permissions to the log and exported again with normal permissions. Verified both signature chains, the profile and entitlement set, packaged resources, file modes and matching symbols for both architectures. The corrected mac beta upload succeeded. App Store Connect reported 0.3.0 (7) VALID, exact en-US What to Test, Beta App Review APPROVED, and both testing states IN_BETA_TESTING. Independent group readback included build 7 in Internal, Friends and Public Beta. The public link remains enabled.

## Summary of Changes

Implemented the 27 behavioral findings and six presentation refinements. Delivered the signed universal CueGlass 0.3.0 (7) build from 157c8a5 on TestFlight and verified active internal and external testing with all three authorized groups. Added the 144-word trial script. The local pickup returned exactly and the timed read ended after 60.03 seconds. Accelerated 60 Hz and 120 Hz runs covered 648,000 updates with no reverse steps. The maximum 26 ms callback and real hardware, accessibility, speech, older macOS, sustained playback and cross-Mac checks remain in the manual plan.
