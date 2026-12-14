# Architecture Decision Records

One file per decision, named `NNNN-<kebab-title>.md`. Each record carries Title, Status, Date, Context, Decision and Consequences. Status is `proposed`, `accepted`, `deprecated` or `superseded by NNNN`. An accepted record is never rewritten into a different decision; a changed decision gets a new record that supersedes it.

| ADR | Title | Status |
|---|---|---|
| [0001](0001-native-document-and-immutable-take.md) | Native document ownership with an immutable take and a pure timeline | accepted |
| [0002](0002-playback-snapshot-and-rendering.md) | Deterministic playback timeline, immutable take snapshot, TextKit 2 display-linked rendering | accepted — speed clauses superseded by 0004 |
| [0003](0003-icloud-document-storage.md) | iCloud Drive storage of self-contained `.cueflow` documents | accepted |

| [0004](0004-lines-per-minute-direction-and-schema.md) | LPM, direction, bounded navigation and schema | accepted |
| [0005](0005-native-surfaces-commands-and-timing.md) | Native surfaces, commands, timing and reading aids | accepted |
| [0006](0006-public-github-actions-release-build.md) | Public GitHub Actions build and unnotarized prerelease assets | superseded by 0014 |
| [0007](0007-shared-timeline-voice-glide-ceiling.md) | Shared timeline voice-follow glide ceiling | accepted — configuration-change clause superseded by 0013 |
| [0008](0008-spoken-follow-voice-transport.md) | Prefixed spoken transport controls for Follow Voice | superseded by 0009 |
| [0009](0009-follow-voice-command-confirmation.md) | Confirm stable Follow Voice commands and support the short stop phrase | superseded by 0011 |
| [0010](0010-contextual-command-recognition-channel.md) | Use a contextual command channel for Follow Voice controls | accepted |
| [0011](0011-prompter-follow-voice-wake-phrase.md) | Accept Prompter as a Follow Voice command wake phrase | accepted |
| [0012](0012-camera-dock-placement.md) | Camera Dock placement below the camera safe area | accepted |
| [0013](0013-microphone-continuity-and-catch-up.md) | Follow Voice microphone continuity, truthful input routing, and catch-up glide | accepted |
| [0014](0014-app-store-distribution-no-github-binaries.md) | Mac App Store distribution; GitHub publishes no binaries | accepted |
| [0015](0015-mac-app-sandbox-entitlements.md) | Mac App Sandbox entitlements for the App Store build | proposed |
| [0016](0016-app-store-signing-and-fastlane.md) | Provisional App Store signing configuration and fastlane build | proposed |
| [0017](0017-document-type-identifier.md) | `.cueflow` document type identifier `io.gamov.cueglass.script` | accepted |
| [0018](0018-icloud-in-the-app-store-build.md) | iCloud Documents in the App Store build | proposed |
| [0019](0019-rehearsal-and-presentation-handoff.md) | Rehearsal, ownership and leaving a presentation | accepted for TestFlight |

Sources: `CueFlow-Codex-Handoff.md` (product specification), the architect decision note for task `cueglass-v1` (kept outside the repository), Follow Voice task requirements, and the accepted Camera Dock design for `cueglass-jjwt`. Work tracking lives in [Beans](../../.beans/) ([MVP milestone cueglass-aeqt](../../.beans/cueglass-aeqt--cueflow-v1-mvp.md)). Records 0001–0014 and 0017 are delivered; 0015, 0016 and 0018 are proposed. Accepted ADR decisions do not constitute independent acceptance of the application; MVP acceptance remains open. ADR 0001 delivery is tracked by `cueglass-xfha`.
