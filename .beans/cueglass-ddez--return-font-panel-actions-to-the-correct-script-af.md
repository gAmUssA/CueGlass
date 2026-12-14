---
# cueglass-ddez
title: Return font panel actions to the correct script after Other Fonts
status: completed
type: bug
priority: high
created_at: 2026-12-14T09:05:58Z
updated_at: 2026-12-14T13:07:13Z
---

From cueglass-noxv, docs/design/macos-ux-audit.md B03, tested on 1e3f810.

Open Other Fonts in A and close the panel. Select text in B and choose Format → Bold or Italic. In the native probe B stayed unchanged while A became edited and its reading style acquired an internal system font name.

- [x] Scope font management to the right document and purpose. Restore responder-chain routing when the panel closes or key document changes.
- [x] Test two key windows, closing the first window, undo, editor traits, and saved presentation font identifiers.

## Summary of Changes

Other Fonts uses a document sheet. System fonts save by design and weight. It leaves shared font routing alone. The two-window probe changed only the second editor’s selected text through Format → Bold and Italic. The first document stayed clean.
