---
# cueglass-893e
title: Preserve the active output when display selection is canceled
status: completed
type: bug
priority: high
created_at: 2026-12-14T09:05:58Z
updated_at: 2026-12-14T13:07:13Z
---

From cueglass-noxv, docs/design/macos-ux-audit.md B06, tested on 1e3f810.

Present on the operator display. Request the same display again and cancel confirmation. The existing window has already closed, the toolbar still claims to present and the preview driver is no longer authoritative.

- [x] Validate and confirm before tearing down output. Treat selecting the active display as a no-op where appropriate.
- [x] Test Cancel and failed display preparation with a paused or running take. Check window identity, driver, guide, toolbar, selected display and playback state.

## Summary of Changes

Display selection confirms and revalidates before handoff and reselecting the active output does nothing. Synthetic display and native single-screen checks retained the original window, driver, selected screen, snapshot and position on cancel and missing destinations.
