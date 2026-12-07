---
# cueglass-9zas
title: 'Fix shipped voice evaluator completion and recovery (issue #10)'
status: in-progress
type: bug
priority: normal
created_at: 2026-12-07T18:49:42Z
updated_at: 2026-12-07T19:32:30Z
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

Completion needs fresh final-token entry. New text, a backward return, or expiry of the previous reading delivery window establishes attribution; context spans contiguous truth segments. recognizerLagAllowance now comes from max(volatileLatency, finalLatency) plus the tick-quantized final one-token glide (default 1.1 seconds), admitting final-result completions. Recovery keeps its uninterrupted-run/next-speech clip policy and uses the same finite model-derived tail. The last run is bounded too.

Current verification: 130 core tests pass with warnings treated as errors, including a 16-take real replay/one-word truth-partition matrix. Restoring 73c2a16 makes six evaluation tests fail with 16 assertion failures. Removing the retained segment-start guard fails its straddling fixture. Strict repository Swift formatting, beans, and diff checks pass. Existing follower assertions and thresholds are unchanged. Historical correction evidence is recorded below; the revised-reread matrix also records a real missing display completion.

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

## Correction 2

- [x] Derive the recognition tail from volatile/final delivery and replay ticks.
- [x] Restore stalled-display input; add overlap, final-result, and straddling-pair regressions.
- [x] Probe real skip/reread/overlap/short-repeat/pause/ad-lib/revised-final matrix and truth partitions.
- [x] Show regressions failing on 73c2a16 and passing after correction; run full checks.
- [x] Commit separately and deliver correction-2 report.

Correction 2 evidence: all 130 core tests pass with warnings as errors. Final 73c2a16 counterfactual runs 16 evaluation tests and fails six tests / 16 assertions, including restored stalled-display input, model-tail fixtures, overlap and revised-final literal regressions, and truth partition invariance. Removing the retained before.time >= segment.start guard separately fails its new straddling-pair test; restoration passes.

The 16-take matrix preserves common endpoint completion latencies and exact recoveries under one-word truth partitioning. Separate synthesized merged/split overlaps are also pinned. Measured revised-reread case: p0, p1, p1 with token 73 revised gives [395, nil, 1075] milliseconds. Replay jumps 72 -> 44 at 23.25 and first crosses 73 only at 32.35: the earlier reading never visibly completes, so its nil is real missing evidence, not a short cutoff. No app/follower source was changed.

Restored the original no-backward sample fixture as its own [nil, 0] assertion and kept the backward-return variant. Extended-tail rejected inputs now lie beyond the model deadline; old 0.75-second delayed completion is explicitly accepted for the previous reading, and a crossing after its deadline is accepted for the current reading. No expected assertion value or follower threshold was weakened. Follow-up task cueglass-yyx0 remains todo for advisory 4; all three deferred takes still report nil recovery and are pinned in the matrix. No CHANGELOG entry for this test-only correction.
