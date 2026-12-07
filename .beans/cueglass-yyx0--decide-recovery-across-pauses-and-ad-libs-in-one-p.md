---
# cueglass-yyx0
title: Decide recovery across pauses and ad-libs in one passage
status: todo
type: task
created_at: 2026-12-07T19:23:56Z
updated_at: 2026-12-07T19:23:56Z
---

Follow-up from voice-eval review 2, advisory 4 (GitHub issue #10). Decide whether a token-contiguous continuation separated by silence or ad-lib should preserve one recovery search, or close the previous search at its finite recognition tail and next speech start. Do not change this policy in the current evaluator fix.

Use DemoScript p0 and p2 with default Synthesizer/Replay. Pin these takes in the policy decision:
1. read(p0), read(first 3 words of p2), silence(1), read(rest of p2): current nil; extended token-contiguous search recovers 6 words / 2.595 seconds.
2. read(p0), read(first 4 words of p2), silence(1), read(rest of p2): current nil; extended search recovers 6 words / 2.595 seconds.
3. read(p0), read(first 4 words of p2), adlib("um sorry"), read(rest of p2): current nil; extended search recovers 4 words / 1.495 seconds. A sample at 12.70 is on token 77, just after the continuation starts at 12.69.

- [ ] Decide semantics and reconcile laterSpeechCannotSupplyRecoveryForAnEndedSegment.
- [ ] Pin all three real takes with literal expectations and finite bounds.
- [ ] Document whether contiguous continuation counts as moved elsewhere.
