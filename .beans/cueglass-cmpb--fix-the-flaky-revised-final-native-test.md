---
# cueglass-cmpb
title: Fix the flaky revised-final native test
status: completed
type: bug
created_at: 2026-12-07T23:24:28Z
updated_at: 2026-12-07T23:24:28Z
---

## Summary of Changes

lateCorrectedFinalAdvancesWithNewerVolatileRereadWords (added in PR #37) waited a fixed number of scheduler turns for the recognizer worker and failed in CI on PR #38. It now waits for the condition with a 10 s deadline. Reproduced by temporarily delaying the worker by 100 ms.

Remaining limit: the mid-test assertion that a volatile reread does not seek cannot tell that the event was processed, so a slow run can pass it without proving it.
