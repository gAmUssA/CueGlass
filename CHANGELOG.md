# Changelog

## Unreleased

### 0.3.0 (7) TestFlight

- Start with an empty document or a sample. Keep imported draft names, open every dropped script and see which files failed.
- Find a passage with ⌘F, rehearse from the insertion point and return to a temporary mark. Read an estimate before pressing Play. Reuse the measured preview for unchanged local takes.
- Protect unsaved edits during playback. Keep calibration out of the document, scope font choices to their window and keep a running take controllable when another script changes.
- Keep the guide stable in Focus Mode and narrow windows. Improve text contrast, clock labels, keyboard access and microphone status. Show the active timed target and let the reader cancel a countdown or turn off timing.
- Use one Present menu. Cancel a display change without losing output. Stop Presenting returns to a paused preview. Camera Dock offers a separate, named return and explains screen sharing before first use.
- Edit individual shortcuts in Settings. The default Camera Dock shortcut is now ⌃⇧⌘D. Escape remains available to exit. Click-through affects only a playing Floating Window.
- Include a privacy manifest for preferences and voice timing. Show the copyright attribution from LICENSE in About.

### Earlier changes

- Open the editor window in the center of the screen instead of near the lower-left corner.
- `fastlane mac beta` sets the TestFlight What to Test text from `fastlane/testflight/what-to-test.txt` and refuses text written for an earlier build.
- Raise the build number from 5 to 6 (version stays 0.3.0) to ship the Dark appearance and Follow Voice fixes to TestFlight.
- Compile the developer window-capture diagnostic only in Debug builds.
- Keep inspector text and tabs readable when launching in Dark appearance, including the narrow-screen popover, and follow appearance changes directly from their native host.
- Fix Follow Voice holding one word short when a late corrected result is followed by a coincidental word from a reread; keep the recovered endpoint on the preferred script/query alignment and at or before its endpoint, and preserve the existing match and jump safeguards (bean cueglass-ebst).
- Mark the `Experiments/VoiceFollow` prototype as frozen historical evidence and list its unfixed findings (issue #10).
- Update fastlane to 2.242.0 and keep the lockfile installable on Ruby 3.2.2; `mac beta` and `mac release` are NOT RUN on this version.
- Document external speech-model options for Follow Voice, including streaming, sandbox and privacy constraints, and a proposed WhisperKit base.en spike; no recognizer or dependency is added (bean cueglass-srpv).
- Configure iCloud Documents for `ReleaseAppStore` with the proposed `iCloud.io.gamov.cueglass` container, a dedicated Info.plist and iCloud entitlements (proposed ADR 0018, bean cueglass-e6tb). Add unsigned App Store/Local configuration guards and regression cases. The owner must register the container, enable iCloud Documents on the app ID and regenerate the App Store profile before export; no signed iCloud build, two-Mac sync or conflict recovery is verified. Local builds remain iCloud-free.
- Add the public TestFlight beta link to the README and rebuild the README with a download table, badges and requirements.
- Raise the build number from 4 to 5 (version stays 0.3.0) for the first upload with iCloud Documents; build 4 is already in App Store Connect.
- Raise the build number from 3 to 4 (version stays 0.3.0) so the next TestFlight upload is accepted; build 3 is already in App Store Connect.
- Add `LSHandlerRank` to both document types (bean cueglass-24q4): `Owner` for CueGlass Script (`io.gamov.cueglass.script`, CueGlass's own type) and `Alternate` for Text Import (`public.plain-text`, `public.rtf`), so CueGlass does not become the default app for every `.txt` and `.rtf`. This removes the cause of the ITMS-90788 warning App Store Connect sent after the first TestFlight upload (build 3, 2026-12-06), which was delivered. That the warning is gone is NOT confirmed: only a new upload can show it, and that upload is NOT RUN. `scripts/check-document-type-ranks.sh` rejects a document type without a valid rank, and `scripts/test-app-store-config.sh` runs it and asserts the built ranks.
- Link the CueGlass product page (gamov.io/cueglass, with privacy and support pages) from the README, and record the owner's 2026-12-06 decision that the Mac App Store price is 4.99 USD (beans lzu7, nfv9, pili; it was 3.99). The price is not set in App Store Connect yet. ADR 0014 is not rewritten.
- README: say CueGlass is open source under the MIT License with freely available source, that the signed build will be on the Mac App Store, and that a TestFlight invitation link will be added when the owner provides it. No link is published yet.
- Record the first `fastlane mac beta` upload (ADR 0016 Observed (g), OBSERVED 2026-12-06): exit 0 and the package was uploaded to App Store Connect after the app record was created and the document type identifier was fixed (ADR 0017). Build processing and TestFlight availability are NOT confirmed, the minimum API key role is unconfirmed, and `mac release` is NOT RUN.
- Rename the `.cueflow` document type identifier from the placeholder `com.example.cueflow.script` to `io.gamov.cueglass.script` (ADR 0017). The owner's `fastlane mac beta` upload was rejected by App Store Connect with error 90847 for the `com.example.` prefix; this removes that one rejection cause and does not claim the package validates or uploads. The `.cueflow` extension, file format and local bundle identifier do not change, and files saved before the rename are expected to open by extension (a Finder open on the owner's Mac is NOT RUN). `scripts/check-document-type-identifiers.sh` rejects `com.example.` document type identifiers, and `scripts/test-app-store-config.sh` runs it.
- Export the Mac App Store package from `mac build` with manual signing (Apple Distribution, 3rd Party Mac Developer Installer, and the CueGlass Mac App Store profile). `mac build` reads no App Store Connect API key. On the owner's Mac the previous cloud-signing export failed, and a one-off manual export produced a signed package. The committed `mac build` lane is OBSERVED 2026-11-28 (main `a8af03c`, exit 0, `fastlane/build/CueGlass.pkg` of 4,885,456 bytes, signed by `3rd Party Mac Developer Installer: Viktor Gamov (3ZMBGR95M8)`, no App Store Connect key). That lane run is separate from the one-off export. The one-off package and the committed-lane package are not validated, uploaded, reviewed, or notarized (ADR 0016). `mac beta` and `mac release` are NOT RUN. This repo's Gemfile requires Ruby 3.2.2 or newer.
- Add a provisional ReleaseAppStore configuration (bundle identifier io.gamov.cueglass, hardened runtime, the proposed ADR 0015 entitlements), fastlane lanes and a configuration check (ADR 0016). A separate notarization (the Developer ID path) is not a step of the App Store lanes.
- Propose the Mac App Sandbox entitlements for the App Store build (ADR 0015); no code or signing change.
- Add the MIT license, and rewrite the README install section for build-from-source with signed builds coming to the Mac App Store; state that CueGlass needs macOS 14 and that Follow Voice needs macOS 26 or later.
- Stop publishing binaries on GitHub: CI now only builds and tests, and signed builds will be distributed through the Mac App Store (ADR 0014). The source stays free under MIT.
- Name the built app CueGlass.app, including the app inside the release ZIP. The module, scheme, bundle identifier, UTI, and .cueflow extension stay CueFlow.
- Show human titles for playback shortcuts. Hide Save to iCloud, Request iCloud Download, and Refresh iCloud Status when no container is configured. Add Zoom and Bring All to Front to the Window menu.
- Start a new document with text that still begins "Welcome to CueGlass" and now says how to open a file and press Play.
- Show a four-step Welcome tour on first launch, anchored to the script, pace, Play, and Present. Replay it from Help ▸ Welcome Tour. Manual rows for that tour are T1–T7.
- Keep the Welcome tour popover on its control when the inspector opens or closes and the toolbar shifts.
- Keep a running take's Follow Voice catch-up pace when the Display picker, a closed Camera Dock's placement controls, or a live Dock nudge changes only the placement.
- Describe the notch-integrated island, the prompt below the housing band, and the plain-tray opt-out in the Camera Dock first-use explainer and the README.

## 0.3.0 — 2026-10-17

- Validate Camera Dock fit using its resolved attached height, without reserving unused detached controls.
- Show Load Latest failure and retry guidance alongside the pending-script notice.
- Keep playback paused with its position retained when Camera Dock cannot restore Output.
- Synchronize the Follow Voice audio clock with captured-buffer timestamps across microphone recovery.
- Add Camera Dock, a camera-adjacent prompter with a notch-attached island, animated expansion and collapse, centered reading line, and integrated controls. Displays without a notch can use an emulated island or a plain tray.
- Add per-display placement controls and a matching operator preview while preserving the shared playback session and Reduce Motion support.
- Add a microphone picker and capture recovery across audio-device changes for Follow Voice, with quicker bounded catch-up to confirmed speech.
- Reorganize the inspector into Text, Playback, and Output tabs and refine the Quiet Studio toolbar, editor notices, preview captions, timers, and Controls panel.
- Keep macOS 14 as the minimum system version; Follow Voice requires macOS 26 or later. GitHub binaries remain unsigned and unnotarized.

## 0.2.0 — 2026-10-15

- Add opt-in macOS 26+ Follow Voice with on-device speech analysis, explicit microphone/model consent, bounded script alignment, and adaptive presenter-paced scrolling while retaining macOS 14 compatibility.
- Add prefixed Pause, Resume, Stop Following, and Stop Take voice commands using either “CueGlass” or “Prompter” as the wake phrase, with an isolated contextual command channel; keep manual controls authoritative and Timed Scrolling separate ([ADRs 0007–0011](docs/adr/README.md)).
- Improve Follow Voice model-install diagnostics, microphone startup ordering, and inspector status readability.
- Keep the release unsigned and unnotarized under the existing GitHub Actions distribution plan; signing and notarization remain deferred.

## 0.1.1 — 2026-10-14

- Harden Timed Scrolling, pace/style Undo and Redo, and presentation recovery; preserve selected displays when monitors reconnect and reject malformed documents safely.
- Show pending Timed Scrolling readiness and cancellation, preserve the editor selection during metadata refreshes, and keep fullscreen output noninteractive.
- Simplify the project README for people trying CueGlass, clarify the local-first and unsigned-release status, and move build and implementation guidance to `AGENTS.md`.

## 0.1.0 — 2026-10-13

- Keep toolbar pockets clear of the take bar and first editor/inspector rows, preserve usable 980/1002/1280 sizing and Controls key routing, and render authored black RTF legibly in Dark without changing stored source.

- Implement the native CueFlow teleprompter with source-preserving TXT/RTF import, versioned documents, rich editing, derived typography, deterministic display-linked playback, reading anchors, selected-screen output and independent reflections.
- Add real iCloud Documents configuration/discovery/download/metadata integration, honest local mode, immutable takes, future-version save protection, and native Versions/copy recovery paths.
- Add core and AppKit integration tests, synthetic fixtures, build/test commands and explicit hardware/two-Mac validation procedures.
- Record document/session/timeline and cloud ownership in ADR 0001. Commit the XcodeGen specification and real project/shared scheme as required.

- Extend the private prototype with mandatory R10–R16: floating presentation, compact Controls, LPM pace, paragraph/reverse/scrub navigation, remappable app-local commands, countdown/timed reading and static reading aids.
- Replace dense control rows with the native Quiet Studio toolbar/stage/inspector hierarchy and persist source-backed research/concept. Adopt ADR 0004/0005 without rewriting earlier accepted decisions.
- Protect every rejected native reload, make Load Latest transactional, disclose saved missing-font fallback and fix effective iCloud plist selection. Add current-contract regression/state/geometry tests; retain the explicit Xcode scheme-launcher and manual hardware/cloud gaps.

- Correct Quiet Studio preview composition, compact inspector, balanced panes, semantic state pill, source-safe paragraph decoration and locked-editing action; match the native floating grip and HUD.
- Run the full native integration suite through the normal DebugLocal scheme with an app-linked unhosted bundle, avoiding the hosted launcher assertion and duplicate Core package type identity.
- Integrate the owner-requested Reading Line artwork through native Icon Composer compilation, including compiler-generated fallback resources while retaining macOS 14 deployment metadata.
- Synchronize fullscreen and preview background mattes on initial render and color changes, preserving independent floating-window and text-panel opacity; add an actual-controller native regression.
- Preserve reading anchors and running intent through chunked measurement, install final Timed geometry atomically without rebasing its budget, and keep infeasible Restart plans cancelled with the solver reason visible.
- Settle final viewport geometry with two bounded preparation passes before atomic Timed completion; verify the actual final TextKit fragment after typography and resize on short and asynchronous scripts.
- Honor later pause, sleep, close, Restart and scrub during preparation by keeping deferred starts in the Session; reprepare on authoritative viewport handoff so both bounded passes install settled end and anchor geometry. Add native regressions across both passes, running navigation, second-document claims and original Timed budgets.
- Add a public GitHub Actions build/release pipeline for universal unsigned, unnotarized prerelease assets, with checksums and explicit release notices; defer signed distribution and iCloud validation to the next milestone.
