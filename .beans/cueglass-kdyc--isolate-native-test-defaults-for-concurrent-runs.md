---
# cueglass-kdyc
title: Isolate native test defaults for concurrent runs
status: todo
type: bug
priority: normal
created_at: 2026-12-07T22:52:58Z
updated_at: 2026-12-07T22:52:58Z
---

Reviewer finding during darkmode: OperatorFeatureTests writes UserDefaults.standard in the persistent xctest domain (including cameraDockPreferences around lines 2698–2721, 2780–2798 and 3255–3307). Concurrent native test runs on one Mac share that domain and can overwrite each other, causing false preference-preservation failures. Two such failures occurred in the first darkmode full run and did not recur in isolated or later full runs; concurrency is a likely cause, not independently proven here.

- [ ] Give each native test run an isolated defaults suite, for example derived from CUEFLOW_TEST_ROOT, and route application/test preference access through it.
- [ ] Preserve and restore any existing test preferences without writing the shared xctest domain.
- [ ] Verify concurrent runs cannot observe or overwrite each other’s cameraDockPreferences.

Follow-up only: do not fold preference infrastructure changes into the darkmode fix.
