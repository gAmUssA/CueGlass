---
# cueglass-noxv
title: Audit the CueGlass macOS experience from first script to live take
status: completed
type: task
priority: normal
created_at: 2026-12-14T08:50:30Z
updated_at: 2026-12-14T09:31:43Z
---

Review the existing app against macOS conventions and the needs of presenters. Deliver an evidence-based, prioritized critique with specific recommendations and acceptance checks. Keep product behavior unchanged during this review.

- [x] Establish intended workflows, platform baseline, known gaps and design decisions.
- [x] Trace document, editing, focus, playback, presentation and recovery behavior.
- [x] Exercise key paths and verify visual, keyboard and accessibility findings where available.
- [x] Write and check the prioritized audit against source, tests and Apple guidance.

## Summary of Changes

- Published the local macOS audit in docs/design/macos-ux-audit.md and linked it from the design guide. The audit covers 27 behavior findings and six presentation refinements, with priorities, code references, proposed actions and retest scenarios. Application code and acceptance gates are unchanged.
- Produced an offline visual review and a 16-page PDF in .build/ux-noxv using captured windows and a labeled layout proposal. Verified all pages, local navigation, enlarged screenshots, Chromium layouts at six widths, a WebKit load and 107 references to source lines at 1e3f810.
- Ran the 139-test core suite and 192-test native suite successfully. Additional isolated tests reproduced the six highest-priority problems. Rechecked Undo through both the Edit menu and ⌘Z with closed undo groups on disposable documents. Recorded debug preparation timings and a scoped CPU/Hangs sample.
- Opened cueglass-t3vo, cueglass-wc5z, cueglass-ddez, cueglass-op75, cueglass-613i and cueglass-893e for the six primary defects. Hardware, external assistive-technology checks, live speech, cloud and sustained profiling remain open.
