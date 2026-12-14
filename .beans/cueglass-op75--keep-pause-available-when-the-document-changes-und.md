---
# cueglass-op75
title: Keep Pause available when the document changes under an active take
status: completed
type: bug
priority: critical
created_at: 2026-12-14T09:05:58Z
updated_at: 2026-12-14T13:07:13Z
---

From cueglass-noxv, docs/design/macos-ux-audit.md B04, tested on 1e3f810.

Replace a nonempty source with an empty revision while the copied take runs. The operator toggle asks for text and the take keeps running. Injected using ScriptDocument replacement on a local document.

- [x] Handle pause and countdown cancel against the active snapshot before checking whether a new script can start. Keep the highlighted paragraph tied to the displayed revision.
- [x] Test empty and whitespace revisions, explicit paused loading, Stop Take and every transport entry point without cloud access.

## Summary of Changes

Pause and countdown cancellation now precede new-script checks. Resume and Dock use the active snapshot. Empty replacements cannot be loaded and mismatched paragraph markers are hidden. Native replacement and failed-load tests preserve the take.
