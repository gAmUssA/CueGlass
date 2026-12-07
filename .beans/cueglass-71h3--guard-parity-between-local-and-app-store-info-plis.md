---
# cueglass-71h3
title: Guard parity between Local and App Store Info plists
status: todo
type: task
created_at: 2026-12-07T02:57:43Z
updated_at: 2026-12-07T02:57:43Z
parent: cueglass-ffq6
---

Review advisory 4: add a normalized plist-parity check between CueFlow/Resources/Info.plist and Configuration/Info-AppStore.plist. Allow only NSUbiquitousContainers and the container identifier string to differ. Cover microphone text, encryption declaration, category, version keys and other shared metadata.

- [ ] Add a parity guard with explicit allowed differences
- [ ] Include accepting current files and independent rejecting shared-metadata mutations
- [ ] Integrate into the normal configuration harness and document verification
