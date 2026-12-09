---
# cueglass-0xk4
title: Open the editor window in the center of the screen
status: completed
type: bug
priority: normal
created_at: 2026-12-09T01:05:12Z
updated_at: 2026-12-09T01:05:12Z
---

The operator window opened at a fixed point (100, 100). Owner request.

- [x] Center the window when it is created
- [x] Test fails without the fix and passes with it
- [x] Check a real launch

## Summary of Changes

The operator window now calls center() after sizing. Native suite: 192 tests pass, and the new test fails without the fix. A fresh DebugLocal launch put the 1280x800 window at x=612 on a 2505-point-wide visible screen.
