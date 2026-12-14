---
# cueglass-441r
title: Check inspector geometry against the window accepted by AppKit
status: completed
type: bug
priority: normal
created_at: 2026-12-14T15:39:40Z
updated_at: 2026-12-14T15:41:13Z
---

Both PR #44 jobs failed at OperatorAuditTests.swift:921. The 1002 by 800 request yields a 1002 by 674 frame on the runner. Verify the inspector preserves the frame AppKit accepts while retaining compact-layout and guide checks.

- [x] Reproduce sizing on a constrained display.
- [x] Assert compact size and check the actual frame before and after opening and closing.
- [x] Run the focused test and strict checks before pushing to both GitHub jobs.

Both jobs reported 1002 × 674 for a requested 1002 × 800. An AppKit probe reproduced the failure on this Mac by requesting 1536 points on a 1410-point display. AppKit returned 1410 before inspector presentation and preserved the entire frame across both transitions. The probe also passed at 800, 674 and 640 points.

## Summary of Changes

Compare the applied size with AppKit’s screen-constrained size, then require the complete frame to stay unchanged when the inspector opens and closes. Retained both compact widths, text layout, anchor and playback assertions. The focused Swift Testing case passed ten repetitions. Strict formatting and diff checks passed. No application or build inputs changed.
