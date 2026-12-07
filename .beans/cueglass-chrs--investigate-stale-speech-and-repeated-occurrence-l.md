---
# cueglass-chrs
title: Investigate stale speech and repeated-occurrence local overshoot
status: todo
type: bug
created_at: 2026-12-07T22:30:32Z
updated_at: 2026-12-07T22:30:32Z
---

Follow-up from cueglass-ebst review 2; pre-existing local-alignment behavior, outside that correction and not an acceptance blocker for it. Reviewer reports the same behavior in the original base and corrected candidates.

A stale ad-lib run can combine with one newly spoken word into an adjacent match: flask of [you] from the scores 7 and beats the true current the harbor light chain at 6 whenever the local window includes token 26. The new same-alignment retry guard prevents cueglass-ebst from opening that window early, but does not alter this existing direct local-match rule.

A separate reviewer-reported custom-script case repeats a phrase within the local window: from position 5, fed the old lamp selects the later occurrence ending at 16 rather than the intended occurrence ending at 11. The full custom script was not included in the review brief and must be reconstructed or obtained before claiming an exact reproduction.

- [ ] Reproduce stale ad-lib plus fresh-word overshoot through the direct local rule with a deterministic trace.
- [ ] Reconstruct and pin the repeated-phrase wrong-occurrence case, including the complete script fixture.
- [ ] Evaluate a scoped fix while preserving local forward-only motion, ambiguity safeguards, adjacent-word evidence and manual priority.
- [ ] Compare replay behavior and add failing-then-passing regressions before changing the policy.

These are reviewer findings, not live microphone observations; no fix is attempted in cueglass-ebst correction 2.
