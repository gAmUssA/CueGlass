---
# cueglass-ebst
title: Investigate ignored revised final token before a reread
status: in-progress
type: bug
priority: normal
created_at: 2026-12-07T19:50:29Z
updated_at: 2026-12-07T22:33:41Z
---

Follower follow-up from voice-eval review 3 advisory 4; related evaluator bug cueglass-9zas and GitHub issue #10. No app/follower behavior is changed in the evaluator task.

Reproduce with DemoScript, default SyntheticOptions except revisedTokens = [73], and steps read(p0), read(p1), read(p1), where p0 = 0..<39 and p1 = 39..<74. The final result confirming token 73 for the first p1 reading becomes available near 22.24 seconds but does not advance the display. Replay jumps from token 72 to 44 at 23.25. Its only later crossing into 73 is 72.5 at 32.30 -> 73 at 32.35, completing the reread. Evaluator latencies are [395, nil, 1075] milliseconds; the nil reflects no observed completion for the earlier p1 reading.

- [x] Trace transcript accumulation and follower decisions when the first final result arrives during the reread.
- [x] Determine whether the final token should advance before reacquisition, and document the intended behavior.
- [x] Add a deterministic follower regression and fix the behavior if confirmed.
- [x] Verify existing following and manual-priority contracts without loosening thresholds.

## Summary of Changes

Confirmed a local candidate-selection defect, not a transcript-merge loss: the final corrects notebook at token 73, but a higher-scoring isolated the at 75 hides the supported endpoint at 73. Preserve the original confidence decision and select an adjacent-match endpoint only when needed; reapply unchanged match/trailing limits, require the same scriptStart/queryStart as the preferred alignment, and never let the retry endpoint exceed its endpoint. A supported same-alignment pair previously shadowed by an isolated endpoint can now advance, including after a manual resume in the tentative state (85 or 90 / steady pattern know knew can reach 95); this exposes the accepted risk of the existing two-adjacent-word rule. Whole-script reacquisition, ambiguity, backward-jump and manual-priority rules are unchanged.

Added literal replay and narrow policy/aligner regressions, plus a 41-take safety/completion matrix covering all sentence-final revision positions. The replay and policy regressions fail with the original policy (six assertions). Within that 41-take matrix only, the target take changes: completion [395, nil, 1075] becomes [395, 1060, 1075] ms, display reaches 73 at 22.30 s, and the 23.25 s jump starts at 73 rather than 72. All other matrix samples and decisions are identical. All 41 matrix takes retain zero false forward/quiet motion; backward and jump counts are unchanged. This is not general evidence of no additional forward ad-lib motion outside the matrix.

Initial candidate verification: 137 Core tests and 190 native tests passed; strict Swift formatting, beans check and diff whitespace checks passed. A native injected-source regression confirms local advancement with a newer volatile suffix, waits for finality before a backward seek, then reacquires. No microphone capture or actual Apple event-order observation was performed. Updated speech-following design notes and CHANGELOG; no documented contract changed, so no ADR was added.

- [ ] Lead acceptance (intentionally left in-progress).

## Review correction 1

- [x] Reproduce and bound local fallback endpoints; demonstrate ad-lib regressions failing without the bound.
- [x] Clarify the matrix scope and supported-pair trade-off in the design note and summary.
- [x] Record experiment policy drift without editing Experiments.
- [x] Verify the correction and commit separately for lead acceptance.

Advisory 3: the reviewer notes that Experiments/VoiceFollow/Sources/VoiceFollowCore/FollowPolicy.swift retains the pre-fix rule and already differs from shipped Core; intentionally left unchanged in this task.

Correction 1 verification: added the preferred-endpoint upper bound and three parameterized ad-lib regressions (106 / folks near you right the; 13 / the a and a; 25 / see the right could really). All three fail without the bound (six assertions) and hold with it. All 41 paired replay traces are identical before/after this correction, including every display sample, decision and recorded metric; the original revised-final recovery remains [395, 1060, 1075] ms. Full Core suite: 138 tests passed; native suite: 190 tests passed, including the real-coordinator injected-source regression. Strict Swift lint, beans check and diff whitespace checks passed. No existing test literal or threshold changed. Lead acceptance remains open.

## Review correction 2

- [x] Reproduce the tentative-state overshoot and restrict retries to the preferred alignment starts.
- [x] Document the tentative supported-pair trade-off and file the pre-existing matching discovery.
- [x] Verify regressions, replay matrix and native integration; commit separately with an explanatory body.

Follow-up bug cueglass-chrs (todo) records the reviewer-reported pre-existing stale-speech adjacent-pair overshoot and repeated-phrase wrong-occurrence selection; neither is fixed in this task.

Correction 2 verification: the retry now requires both scriptStart and queryStart to match the preferred alignment, in addition to the endpoint bound. Six tentative resume/ad-lib/read regressions fail without this constraint (26 assertions) and pass with it; their peak 14-token overshoot and backward recovery jumps disappear. The p=9 read trace is pinned to [9, 9, 12, 13, 14, 15, 16]; the first correct advance waits one extra word rather than losing recovery. Both tentative steady pattern know knew probes (resume at 85 or 90) still reach 95, and that trade-off is documented. All 41 paired replay traces remain identical before/after this correction, including every recorded sample, decision and metric, with the original [395, 1060, 1075] ms completion unchanged. Full Core suite: 139 tests passed; native suite: 190 tests passed. Strict Swift lint, beans validation and whitespace checks passed. No existing assertion or threshold changed. Separate commit includes an explanatory body; lead acceptance remains open.
