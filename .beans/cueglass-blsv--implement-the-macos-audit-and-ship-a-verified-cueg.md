---
# cueglass-blsv
title: Implement the macOS audit and ship a verified CueGlass TestFlight build
status: in-progress
type: task
priority: high
created_at: 2026-12-14T12:56:38Z
updated_at: 2026-12-14T13:25:09Z
---

User requested all findings in cueglass-noxv and a TestFlight build for hardware and user trials.

- [x] Verify signing, App Store Connect, version and build baseline.
- [x] Fix and verify B01–B06 with the six linked bug records.
- [x] Implement and verify B07–B13, rehearsal, timing and countdown.
- [ ] Implement and verify B14–B21, ownership, shortcuts and presentation.
- [ ] Implement and verify B22–B27 and A01–A06, readability, focus, import and layout.
- [ ] Validate workflow improvements, long-script preparation and regression matrix.
- [ ] Record ADR changes, user docs, version, What to Test and hardware test guidance.
- [ ] Run release checks and review the shipped source.
- [ ] Upload mac beta, verify processing, notes and testing availability.

The owner authorized TestFlight distribution to Internal, Friends and Public Beta, matching build 6.

B14–16, B21, B25 and B26. Added explicit, confirmed Dock return and a safe stop, pre-exposure disclosure, microphone indicators on both control surfaces and recoverable controls. Verified 116 native operator tests, 62 operator/voice tests, local window flags and simulated speech-state renders. Physical microphone behavior remains a hardware check.
