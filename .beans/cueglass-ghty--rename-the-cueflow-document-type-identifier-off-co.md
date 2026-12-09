---
# cueglass-ghty
title: Rename the .cueflow document type identifier off com.example
status: in-progress
type: task
priority: normal
created_at: 2026-12-06T20:59:29Z
updated_at: 2026-12-09T01:05:13Z
---

App Store Connect rejected the fastlane mac beta upload with error 90847 (owner-observed): the .cueflow document type used the placeholder identifier com.example.cueflow.script, and Apple disallows identifiers starting with com.example. Rename it to io.gamov.cueglass.script. The .cueflow extension, public.json conformance and file format do not change. Bundle identifiers for the local configurations stay com.example.cueflow.

- [x] Rename the identifier in Info.plist (document type and exported type), ScriptDocument.nativeType and Info-iCloud.plist.example
- [x] Update AGENTS.md and the naming bean that list the old identifier
- [x] Add a credential-free guard rejecting com.example. document type identifiers
- [x] Wire the guard into scripts/test-app-store-config.sh with the historical 87186a7 Info.plist as the reject case and the new plist as the accept case
- [x] Record the compatibility decision in ADR 0017 and list it in docs/adr/README.md
- [x] Add a manual Finder row for opening a pre-rename .cueflow file
- [x] Add a CHANGELOG entry
- [x] Run core tests, native tests, swift-format, the App Store config harness and beans check
- [ ] Owner: open a pre-rename .cueflow file from Finder with the new build (needs the owner's Mac)
- [x] Owner: re-run the upload and confirm 90847 no longer appears (OBSERVED 2026-12-06: mac beta exited 0 and the package was uploaded; processing in TestFlight is not confirmed)

## Update (2026-12-08)

Build processing and TestFlight availability are now confirmed for later builds: build 6 processed VALID and Apple approved it for beta testing. Earlier 'processing not confirmed' lines are historical.

2026-12-08: the owner reports .cueflow files open normally. Whether one was saved before the rename is not stated.
