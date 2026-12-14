# CueGlass 0.3.0 (7) · Rehearsal and presentation

14 December 2026 · [Build 6 audit](macos-ux-audit.md) · [Ownership and presentation decisions](../adr/0019-rehearsal-and-presentation-handoff.md) · [Full test plan](../MANUAL_TEST_PLAN.md)

The shortest rehearsal starts with a paste into an empty script. Find a phrase with ⌘F, put the insertion point on that line and choose **Start Here**. Click **Play**. Space pauses the focused preview. **Stop Presenting** leaves a paused local take. **Stop Take** unlocks editing.

## Presenter trial

Use the [144-word ferry script](../../Fixtures/rehearsal.txt) or another disposable script. The pickup phrase in the ferry script is “silver compass” in the third paragraph. For a full timed read, return to the beginning and enter 60 seconds. For a first-use trial, give the participant the tasks without the instructions above. Record how long it takes to read the first correct line, any unwanted motion or exposure, the first missed control and what helped the reader recover.

| Ask the presenter | Observe |
| --- | --- |
| “Paste this script, find ‘silver compass’ and read that passage twice.” | Only the pasted words appear. Find, Start Here and Return to Rehearsal Mark preserve the pickup. Space types in the editor and controls the focused preview. |
| “Cancel the countdown, then finish this passage in a minute.” | The digit disappears immediately. An impossible time explains the range in seconds and leaves the script editable. A valid time shows the target, pace, remaining time and Turn Off with the inspector closed. |
| “Make the words bigger and prepare a second script while the first runs.” | Focus Mode, window resizing and the inspector keep the same line on the guide. The second script can open, edit and save. Trying to play it identifies the active script and leaves a running take alone. |
| “Check the mirror, change screens, cancel and bring the words back here.” | LEFT, RIGHT and the guide align on the glass. Cancel preserves output. Escape leaves a paused preview. Compare the same phrase before and after the switch. Save during calibration and reopen to verify the original text. |
| “Try floating over a call, then move beside the camera.” | Check the first-use warning before any words appear. Use a private sharing test with sample text. Check which windows the recipient sees. Dock accepts clicks even with Floating click-through on. Only the named Return command restores the earlier destination and play intent. |
| “Pause by voice, then switch the microphone off.” | On a supported Mac, compare both CueGlass control surfaces and the system microphone indicator. A spoken pause can leave command listening active. Stop Follow Voice ends capture. Try a disconnected input and a manual takeover. |
| “Repeat the pickup using your usual keyboard, remote or assistive technology.” | Check focus order, shortcut recording and cancellation, editable text, spoken units, microphone state, announcements and recovery when controls hide. Stop Take and undo an edit. Save, close and reopen. |

Use TestFlight feedback to record Mac model, macOS, build, display configuration, mirroring, input device and the last action before a problem. Leave personal scripts, meeting windows and microphone recordings out of reports.

## What changed

| Audit | Implementation and checks |
| --- | --- |
| B01–B03 | Locked text undo and redo preserve the edit history and unsaved flags. Calibration draws over the prompt and estimates line capacity on the operator side. Presentation font choices stay with their document. Checked Undo, Redo, autosave, reopening and two-window formatting. |
| B04–B06 | Pause and cancellation work with an empty newer revision. Play and a preview click focus the transport. A canceled display change or reselecting the current display keeps the active output. |
| B07–B10 | Blank documents offer Open Script and an optional, undoable sample. Idle edits update the preview. Empty input cannot start a take. Find, Start Here, a temporary mark, direction and the current-line indicator support pickups. |
| B11–B13 | Countdown digits clear synchronously. Timer errors report the limit and a feasible duration when available. A rejected first timer releases the editor. The session selects Play Forward, Restart, Resume or Cancel from playback state. |
| B14–B16 | One script owns a prepared or live take. Show Active Script identifies it. Stop Presenting and Return have separate outcomes. Both control surfaces distinguish command listening from a closed microphone and offer Stop Follow Voice. |
| B17–B21 | Settings, the shortcut recorder and the Welcome Tour have keyboard exits. Shortcut changes preserve aliases and editing commands. Camera Dock defaults to ⌃⇧⌘D. Menus share Present actions, expose one Recents list and hide unconfigured cloud commands. Camera Dock explains sharing before first use. |
| B22–B24 | Contrast warnings account for highlights and transparency. Use High-Contrast Text changes the prompt without altering the script. Clocks, progress, speed, focus movement and event announcements have accessible values or actions. Focus Mode and a compact inspector preserve the reading position. |
| B25–B27 | Hidden controls recover from the keyboard. Warnings remain visible. Click-through applies to Floating only. Multi-file drops keep distinct draft names, explain individual failures and allow display updates between document opens. |
| A01–A03 | Larger, grouped readouts use explicit pace units. Floating controls have a native close button, compact opacity control and a transport label that follows the active action. Countdown digits have a contrasting background. |
| A04–A06 | Tour instructions identify the editor and use current shortcuts. The inspector distinguishes presentation formatting from authored text and window opacity from text backing. About shows the product copyright. |

The [native audit regressions](../../CueFlowTests/OperatorAuditTests.swift) cover document safety, keyboard routing, rehearsal, timing, accessibility properties, geometry, contrast and layout reuse. [Import tests](../../CueFlowTests/IntegrationTests.swift) cover per-file errors, document cancellation and task cancellation. These checks complement hands-on testing.

## Observations on the development Mac

With a 16∶9 script, a 1002-point window now showed a 628-point-wide preview, up from 389. At 1280 × 800, Focus Mode increased the preview from 547 × 308 to 992 × 558 without resizing the window. In the resize check the same UTF-16 offset and fraction of the line stayed on the guide. The 980 × 640 layout was also exercised in both appearances.

A live app-window test opened two files with matching base names and reported a PDF separately. AppKit suggested **Opening remarks 2.cueflow** for the second draft. After a stall during back-to-back window creation, the drop handler was changed to give the display link an opportunity between opens. Four repeats kept the original take running through Save cancellation, with the same take identifier and unchanged source bytes. A genuine display stall still pauses playback.

With the ferry script imported as an unsaved draft, a local app-window run advanced from the pickup and returned to exactly the same position, 1249.6 logical points. A 60-second read from the beginning ended at 60.03 seconds, measured by polling at roughly 30 ms intervals. No backward steps appeared in 1,881 position samples. The original file was byte-for-byte unchanged.

### Long scripts

The table shows median elapsed milliseconds over three runs per case on one Apple silicon Mac. A local optimized ReleaseLocal harness inserted 100,000 synthetic words in an AppKit document. Play was measured from a settled local preview to the running state, before and after reusing an unchanged measured layout. The last column measures a separate step after insertion and includes the edit coalescing delay.

| Words per paragraph | Play before reuse | Play with reuse | Initial preview after edit |
| ---: | ---: | ---: | ---: |
| 10 | 480.5 | 2.4 | 556.7 |
| 100 | 335.6 | 2.4 | 375.0 |
| 100,000 | 240.5 | 3.7 | 475.5 |

A new take still has its own immutable snapshot. A changed revision, style, source, viewport or unfinished layout prevents reuse. Pressing Play during a pending edit uses the newest words. A single dense paragraph can still cost about 105 ms for a one-letter edit on this Mac. Initial layout, opening other windows, frame delivery and real hardware require separate measurements.

### Accelerated playback

A separate optimized, offscreen ReleaseLocal run drove the display callback with one hour of synthetic host timestamps per row. Both scripts contained 100,000 words. The 30 lines/min run used 10 words per paragraph. The 95 lines/min run used 100. The callback time covers the session and viewport update. It excludes WindowServer presentation and the separately sampled progress timer.

| Simulated rate | Lines/min | Updates | Median | 95th percentile | Maximum | Above 2 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 60 Hz | 30 | 216,000 | 0.005 ms | 0.458 ms | 10.824 ms | 102 |
| 120 Hz | 95 | 432,000 | 0.006 ms | 0.588 ms | 26.238 ms | 117 |

Both runs finished in the running state with the original snapshot, text, revision and edit status. No position reversed. The maximum difference from the expected host-time position was below 0.000001 points. After the first ten simulated minutes, sampled memory footprint stayed within 156–173 MiB across the two runs. The runs took about 30 and 66 seconds of wall time. The 120 Hz maximum exceeds a frame interval. Check for visible hitches, long callbacks and layout spikes on a real display with Instruments.

### Remaining acceptance work

Independently check VoiceOver speech, Full Keyboard Access, a real clicker, mirror glass, screen sharing, microphone permissions and disconnects, older supported macOS versions and a sustained 60-minute run. Verify iCloud conflicts and offline behavior on two Macs before making sync claims. Keep the acceptance records in the [manual test plan](../MANUAL_TEST_PLAN.md) open until those observations exist.
