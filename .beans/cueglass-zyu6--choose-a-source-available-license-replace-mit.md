---
# cueglass-zyu6
title: Choose a source-available license (replace MIT)
status: draft
type: task
priority: low
created_at: 2026-12-06T23:33:34Z
updated_at: 2026-12-06T23:33:34Z
---

Tabled 2026-12-06. The owner wants anyone to read the source and build it for themselves, and nobody to distribute binaries. MIT does not do that. Advice given in chat, not legal advice:

- No OSI-approved license can ban redistribution, so this is source-available, not open source.
- Closest off-the-shelf: PolyForm Strict 1.0.0 (personal and noncommercial use, no distribution, and also no modifications; check the text). If people should be able to patch for themselves: PolyForm Noncommercial 1.0.0 plus a one-sentence ban on distributing builds, reviewed by a lawyer. FSL and BSL 1.1 aim at competing use and convert to an open license later, so they fit less well.
- The App Store does not require any license on the source. The owner holds the copyright and can ship the binary under Apple's terms. Check there is no bundled third-party code.
- Copies already published under MIT stay MIT. Outside contributors would need to agree to a relicense; check git history.
- Wording to change if this lands: LICENSE, README, gamov.io/cueglass, the TestFlight beta description, beans qe15 and lzu7, and a new ADR superseding the license part of ADR 0014. Replace 'open source' with 'source-available'.

- [ ] Decide the license and ask a lawyer to read it
- [ ] Check git history for outside contributors
- [ ] Switch LICENSE, README, site, TestFlight text, beans, and add the superseding ADR
