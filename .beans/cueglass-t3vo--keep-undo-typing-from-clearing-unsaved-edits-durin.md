---
# cueglass-t3vo
title: Keep Undo Typing from clearing unsaved edits during a locked take
status: completed
type: bug
priority: critical
created_at: 2026-12-14T09:05:58Z
updated_at: 2026-12-14T13:07:13Z
---

From cueglass-noxv, docs/design/macos-ux-audit.md B01, tested on 1e3f810.

In a disposable saved document insert a prefix, press Play, then use Edit → Undo Typing while playing or paused. The prefix remains in the editor and document, the file still lacks it, both edited and unautosaved flags become false, and Redo disappears. Stop Take preserves the mismatch. Idle Undo succeeds.

- [x] Exercise menu and keyboard Undo and Redo during playback, pause, countdown and after Stop. Keep source edits protected while locked and preserve style and pace undo.
- [x] Check saved bytes, undo stacks, edit flags and immutable take contents against an idle control.

## Summary of Changes

ScriptUndoManager protects native text groups while locked. Style and pace groups remain reversible. OperatorAuditTests checks dirty flags, snapshot, redo after Stop and reread content. The Edit menu and ⌘Z probes passed in Ready, playing and paused windows.
