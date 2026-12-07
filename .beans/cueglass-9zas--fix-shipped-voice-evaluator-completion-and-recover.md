---
# cueglass-9zas
title: 'Fix shipped voice evaluator completion and recovery (issue #10)'
status: in-progress
type: bug
priority: normal
created_at: 2026-12-07T18:49:42Z
updated_at: 2026-12-07T19:10:50Z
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

Completion needs fresh forward entry into the final token by audio end plus Evaluator.recognizerLagAllowance (0.5 seconds), with an observed backward return before a reread can complete. This retains real delayed pre-skip completions without crediting them to rereads. Recovery follows current truth across uninterrupted token-contiguous segments and ends at the run end plus 0.5 seconds, clipped strictly before the next speech starts. The final run has the same finite bound.

Initial candidate: five deterministic tests failed against the original evaluator, but reviewer replay measurements exposed two gaps. Correction: seven additional tests (three literal fixtures and four real Synthesizer/Replay tests) fail on 0bd2bc3 and pass after correction. Full core suite: 126 tests pass with warnings treated as errors. Strict repository Swift formatting, beans, and diff checks pass. Existing follower assertions and thresholds are unchanged; no follower defect was exposed.

No CHANGELOG entry: this changes test support only, and the commit convention requires entries for user-visible changes. No app source or Experiments changes. Lead acceptance remains pending.

## Correction 1 — reviewer requested changes

Candidate 0bd2bc3 discarded real pre-skip completions and misattributed delayed arrivals to rereads. Its exact-audio-end recovery deadline also rejected real lagged recoveries and depended on truth segmentation. The Summary of Changes above now records the corrected implementation.

- [x] Measure real Synthesizer/Replay lag and reproduce both review findings.
- [x] Add real-pipeline and literal-fixture regressions that fail on 0bd2bc3.
- [x] Correct completion attribution and recovery using a finite named lag allowance.
- [x] Verify all core tests, formatting, beans, and diff checks.
- [x] Commit correction separately and deliver correction report.

Correction evidence: measured replay completion lag is 0.355–0.395 seconds; 0.5 seconds leaves two 0.05-second ticks beyond the measured maximum. Whole-paragraph reread resets from token 73 to 44, so returning below the last token is required rather than below the first token (39). Exact 0.5-second tails are accepted, later arrivals rejected, and a new passage start closes recovery immediately. Split and unsplit replay recover at six words / 1.595 seconds; the six-word pause does too.

Two prior hand fixtures were corrected without changing their expected literals: the missed-reading/reread fixture now includes a backward return at 4.25; the beyond-bound recovery fixture places arrival at 6.75 instead of 6.25, since the corrected contract explicitly accepts recognition lag. New assertions separately require recovery at 6.25 and at 6.5 and reject recovery at 6.75. No existing follower test was edited.
