---
# cueglass-guhj
title: Add Find to the script editor
status: completed
type: task
priority: normal
created_at: 2026-10-28T22:36:35Z
updated_at: 2026-12-14T13:18:45Z
---

The Edit menu has no Find. Searching a long script is a behavior addition, so it stayed out of the polish pass.

- [x] Find searches the script editor, including its read-only view during a take.
- [x] Implement Find and Find Next
- [x] Cover it with a native test

## Summary of Changes

Added native Find, Find Next and Find Previous in the document editor. The read-only take keeps search available. Covered the find bar, rehearsal mark through reflow, manual browsing and return to the guide in the native suite.
