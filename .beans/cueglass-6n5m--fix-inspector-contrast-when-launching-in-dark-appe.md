---
# cueglass-6n5m
title: Fix inspector contrast when launching in Dark appearance
status: in-progress
type: bug
priority: high
created_at: 2026-12-07T22:23:37Z
updated_at: 2026-12-07T22:39:25Z
---

TestFlight tester report: build 4 or 5 launched in macOS Dark appearance shows near-black inspector labels and values (Font, Family, Size, Layout, Colors and tabs); editor, stage and toolbar look correct.

- [x] Reproduce with a deterministic native launch-appearance test before fixing.
- [x] Investigate override history and fix root cause; cover both themes, live changes, all tabs, column and popover.
- [ ] Audit other surfaces and capture before/after Dark and Light PNGs.
- [ ] Run checks, add changelog, and commit candidate.
- [ ] Lead acceptance.

Baseline native render test reproduces black inspector headings/tabs in a window created after setting NSApp.appearance to Dark. The October c61b656 override and editor callback have no special documented inspector contract; the Quiet Studio design says operator UI follows system appearance. Removing the redundant proxy allows each native host to supply appearance. Before PNGs are under .build/darkmode/before. Initial harness run exposed delayed SwiftUI unowned-controller teardown; retain test controllers through rendering. No machine appearance setting changed.

Final regression oracle checks public NSControl effective appearances inside SwiftUI (not hosting-view appearance alone or cache pixel equality). Against original inspector code it fails with 42 cold-Dark control mismatches across Text, Playback, Present and column/popover; Light and both live switch directions pass. The original override was introduced in c61b656 with bean cueglass-f1i6; prior dark-editor work cueglass-3085 is separate and retained. Source audit: editor, banner, tour, shortcut recorder, sheets and menus use semantic colors; stage/readout/footer, floating HUD/grip, Camera Dock and placement map intentionally retain paired dark backgrounds and light controls. Authored presentation colors remain independent of system theme. AppDelegate diagnostics now set NSApp appearance before document creation and optionally capture only the owned window using screencapture. Real before screenshots reproduce the exact tester contrast failure; cache composites are insufficient for SwiftUI Form color proof. Final native suite 190/190 passed; core 133/133 passed. Strict formatting, Beans, and diff checks pass.

## Summary of Changes

Removed the inspector colorScheme override and its unused editor-driven state/callback. Retained the editor source-safe rendering adaptation and intentional dark presentation surfaces. Added a native control appearance regression covering Dark and Light creation, both switch directions, all three selected tabs, and split-column/popover hosting. Fixed test teardown by removing closed hosting roots and restoring appearance while controllers remain alive. AppDelegate diagnostics select one appearance before document creation; optional owned-window screencapture provides real visual proof. Added an Unreleased changelog entry, with no version/build or ADR change.

Screenshots: .build/darkmode/{before,after}/launched-screen-1280-{dark,light}-ready.png. Also captured 1002/980 widths and paused takes. All 24 requested diagnostic screen captures exited 0. Original-code native control regression failed with 42 cold-Dark mismatches. Original full suite excluding the new regression passed 189 tests. An intermediate candidate run had two non-reproduced preference failures and a test-host teardown crash; final full run passes 190 tests after teardown cleanup. Cache pixel comparisons were rejected as an oracle because SwiftUI Form caches can misrepresent colors/omit layers. Final proof uses native control appearances and WindowServer screenshots. Lead acceptance remains open.
