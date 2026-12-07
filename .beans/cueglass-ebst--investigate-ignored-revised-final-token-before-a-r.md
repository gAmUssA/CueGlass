---
# cueglass-ebst
title: Investigate ignored revised final token before a reread
status: todo
type: bug
created_at: 2026-12-07T19:50:29Z
updated_at: 2026-12-07T19:50:29Z
---

Follower follow-up from voice-eval review 3 advisory 4; related evaluator bug cueglass-9zas and GitHub issue #10. No app/follower behavior is changed in the evaluator task.

Reproduce with DemoScript, default SyntheticOptions except revisedTokens = [73], and steps read(p0), read(p1), read(p1), where p0 = 0..<39 and p1 = 39..<74. The final result confirming token 73 for the first p1 reading becomes available near 22.24 seconds but does not advance the display. Replay jumps from token 72 to 44 at 23.25. Its only later crossing into 73 is 72.5 at 32.30 -> 73 at 32.35, completing the reread. Evaluator latencies are [395, nil, 1075] milliseconds; the nil reflects no observed completion for the earlier p1 reading.

- [ ] Trace transcript accumulation and follower decisions when the first final result arrives during the reread.
- [ ] Determine whether the final token should advance before reacquisition, and document the intended behavior.
- [ ] Add a deterministic follower regression and fix the behavior if confirmed.
- [ ] Verify existing following and manual-priority contracts without loosening thresholds.
