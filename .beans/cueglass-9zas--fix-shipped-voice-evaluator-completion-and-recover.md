---
# cueglass-9zas
title: 'Fix shipped voice evaluator completion and recovery (issue #10)'
status: in-progress
type: bug
priority: normal
created_at: 2026-12-07T18:49:42Z
updated_at: 2026-12-07T18:54:15Z
---

Address GitHub issue #10 findings 2 and 3 in shipped test support only.

- [x] Add deterministic hand-built completion and bounded recovery regression tests with literal expectations.
- [x] Demonstrate each new test fails with the original evaluator.
- [x] Fix completion attribution and bound recovery, including the last speech segment.
- [x] Run focused and full core tests, formatting, and beans checks; report existing failures without loosening assertions.
- [x] Commit changes and write developer report.
- [ ] Lead acceptance.

Constraints: no app source, Experiments, workflow, README, site, or issue edits. Leave this bug in progress for lead acceptance.

## Summary of Changes

Completion now needs fresh forward entry into the final token during the current reading, before the next skip/reread; contiguous speech can retain recognition lag. Stale positions and jumps beyond the final token are rejected. Recovery is bounded by the inclusive speech-segment end, including the last segment.

Five deterministic evaluator tests fail against the original implementation and pass after restoration. Full core suite: 119 tests pass, also with warnings treated as errors. Strict repository Swift formatting, beans check, and diff whitespace checks pass. Existing assertions and thresholds are unchanged; no follower defect was exposed.

No CHANGELOG entry: this changes test support only, and the commit convention requires entries for user-visible changes. No app source or Experiments changes. Lead acceptance remains pending.
