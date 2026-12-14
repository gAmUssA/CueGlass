---
# cueglass-613i
title: Make Space work after toolbar Play and a preview click
status: completed
type: bug
priority: high
created_at: 2026-12-14T09:05:58Z
updated_at: 2026-12-14T13:07:13Z
---

From cueglass-noxv, docs/design/macos-ux-audit.md B05, tested on 1e3f810.

With the editor focused, toolbar Play leaves the locked editor as first responder. Sending Space via NSApplication, including after a preview click, leaves playback running. The Playback menu does pause it.

- [x] Provide an explicit visible stage focus and transfer focus on successful toolbar Play and stage clicks. Preserve editing and app-local routing.
- [x] Test text input, numeric fields, play, pause, cancel countdown, inspector traversal, editor focus after Stop and same-screen Escape.

## Summary of Changes

The stage takes focus via mouse, Play or Focus Preview. Stop returns to the editor. Real-window probes confirmed Space after toolbar Play and stage click, ⌥⌘P, and Space and Escape on single-screen output. Physical clickers remain a hardware check.
