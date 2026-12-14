---
# cueglass-wc5z
title: Show the calibration pattern without replacing the script
status: completed
type: bug
priority: critical
created_at: 2026-12-14T09:05:58Z
updated_at: 2026-12-14T13:07:13Z
---

From cueglass-noxv, docs/design/macos-ux-audit.md B02, tested on 1e3f810.

Choosing Present → Calibration Pattern… while idle calls replaceSource. An explicit autosave-in-place write and reread of a disposable document yielded the pattern. Undo restored the in-memory script.

- [x] Render a temporary pattern with a visible exit, independent of authored source and document undo.
- [x] Verify save, autosave, close, display changes and cancel preserve the script, revision, edit state, undo history and prior preview.

## Summary of Changes

A reflected calibration target overlays the prompt. Done and Escape remove it. Verified the script, selection, revision, edit state, undo stack, output loss and explicit autosave with a disposable file. The native write probe returned identical bytes.
