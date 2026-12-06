---
# cueglass-24q4
title: 'Fix ITMS-90788: add LSHandlerRank to the document types'
status: in-progress
type: task
priority: normal
created_at: 2026-12-06T23:43:33Z
updated_at: 2026-12-06T23:45:28Z
---

Apple's email after the first TestFlight upload (build 3, 2026-12-06) reported ITMS-90788 for the 'CueGlass Script' and 'Text Import' CFBundleDocumentTypes entries: each should carry an LSHandlerRank value. The delivery succeeded; the warning applies to the next upload.

## Checklist

- [x] Add LSHandlerRank to both CFBundleDocumentTypes entries in CueFlow/Resources/Info.plist (CueGlass Script: Owner; Text Import: Alternate)
- [x] Mirror the ranks in Configuration/Info-iCloud.plist.example
- [x] Add scripts/check-document-type-ranks.sh (exit 0/1/2) and run it from scripts/test-app-store-config.sh with reject and accept cases
- [x] Assert the built ReleaseAppStore Info.plist carries Owner and Alternate for the named types
- [x] CHANGELOG entry under Unreleased; AGENTS.md and docs/ICLOUD_SETUP.md name the new check
- [ ] Owner: upload a new build and confirm the ITMS-90788 warning is gone (NOT RUN)
