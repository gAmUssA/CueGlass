---
# cueglass-2yns
title: General polish pass
status: completed
type: task
priority: normal
created_at: 2026-10-28T16:53:39Z
updated_at: 2026-12-09T00:38:54Z
---

General UI/UX polish of the CueGlass app after 0.3.0. Scope set by operator; specifics found by architect/designer audit.
- [x] Audit and list polish items
- [x] Implement agreed items
- [x] Verify (tests, strict format)

Agreed items from the audit: human shortcut titles, default-document copy, hide iCloud menus when the container id is empty, Present vocabulary, Window menu Zoom and Bring All to Front, and the ADR range in AGENTS.md. Find stays a follow-up bean. The copyright line stays. This bean stays in progress until review.

## Summary of Changes

Shipped the agreed polish items in PR #11. Its independent reviewer and tester passes at 5a9dc1b had 0 blocking findings, which meets the review gate. Deferred advisories are in cueglass-npxy.
