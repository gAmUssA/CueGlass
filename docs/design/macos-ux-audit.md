# CueGlass macOS experience audit

[Build 7 fixes and presenter trial](macos-ux-fixes.md) · The findings and source line references below describe the build 6 baseline.

**14 December 2026 · CueGlass 0.3.0 (6) · DebugLocal · `1e3f810` · cueglass-noxv**

A presenter needs to trust three things at a glance. **These are my words. This is where they will appear. I can stop them immediately.** All three broke in the reviewed build. The most consequential failure happened in a familiar Mac command. Undo Typing during a locked take left the new words on screen, cleared the document’s unsaved flags and left the file without those words.

Fix document safety and control of a live take first. Keep the native document window, the shared rendering geometry and the separate take snapshot. The largest usability gain after those fixes is a short path from opening a script to rehearsing a particular line, with one clear indication of where the prompt is live.

[First six fixes](#protect-the-script-and-the-live-take) · [First rehearsal](#make-the-first-rehearsal-work) · [Operating a take](#make-playback-predictable) · [Mac conventions](#follow-mac-conventions) · [Layout and access](#make-the-window-readable-and-operable) · [Design proposal](#a-simpler-operator-window) · [Verification](#evidence-and-retest-plan)

## How to read the findings

**Blocking** findings (B) concern behavior or a contract gap. **Advisory** findings (A) concern presentation. The product proposals at the end are design choices to test. Priority reflects potential harm and recovery cost, without assuming frequency. A rare path that risks a script can outrank a daily annoyance.

- **P0** protects saved work or control of a take. **P1** removes a substantial interruption. **P2** improves clarity or access to an alternative.
- **Reproduced** means a live native window or menu in an isolated DebugLocal-linked process with synthetic documents and events. **Captured** refers to a window image. **Source** is a code-path finding. **Simulated** means injected UI state. Detailed limits are [below](#evidence-and-retest-plan).
- **High confidence** applies to the specific observed paths. **Medium** identifies an inference or an interaction that still needs hardware, accessibility or user testing.
- Effort is relative. **S** is a local change with a regression test, **M** crosses a controller and views, **L** needs coordinated changes to state or document ownership and multiple workflows.

### The operator’s journey

| Moment | What already helps | What interrupts the task |
| --- | --- | --- |
| Open or paste | AppKit document, rich-text editing, TXT and RTF import | The welcome text is real content. A replacement can leave it on the stage. |
| Rehearse a passage | Shared layout and reading guide | The visible starting point can be discarded. A distant paragraph can stay offscreen in the editor. |
| Choose a reading mode | One pace model, elapsed and remaining time | A rejected timer can appear to keep measuring. The operator can lose the distinction between two kinds of voice pause. |
| Put words by the lens | Floating, Camera Dock and display output share a take | Commands named Present have different effects. Cancel can remove the current output. |
| Recover on air | Pause, Stop Take and explicit reload already exist | Focus can swallow Space. Stop Presenting can restore motion on another window. |
| Correct and repeat | Native Undo, autosave, Versions and Save a Copy | A locked text undo can clear unsaved state. Calibration and font selection can change the wrong content. |

## Protect the script and the live take

| Order | Reproduced problem | Priority | Effort | Local issue |
| --- | --- | --- | --- | --- |
| B01 | Undo leaves edits looking saved | P0 | L | `cueglass-t3vo` |
| B02 | Calibration can replace the saved script | P0 | M | `cueglass-wc5z` |
| B03 | A font command can edit another document | P0 | M | `cueglass-ddez` |
| B04 | An empty new revision blocks Pause | P0 | M | `cueglass-op75` |
| B05 | Toolbar Play leaves Space in the locked editor | P0 | M | `cueglass-613i` |
| B06 | Cancel can close the existing display output | P0 | M | `cueglass-893e` |

### B01 · Undo consumes the edit while the editor is locked

**Reproduced, high confidence.** Start with a disposable saved script. Insert a prefix and press Play. Choose Edit → Undo Typing while running, or pause first and try again. The menu item was enabled. The following results persisted after Stop Take.

The final six trials used a separate document for each state and input route. After inserting “Extra words. ” at the beginning, a local Right Arrow event ended the edit. Each trial required a closed undo group, `isDocumentEdited == true` and `hasUnautosavedChanges == true` before dispatch. Both the native Edit menu action and a queued ⌘Z produced the results below. Earlier attempts with an open undo group were excluded.

| When Undo was chosen | Prefix in editor and document | Prefix on disk | Edited / has unautosaved changes | Redo available |
| --- | --- | --- | --- | --- |
| Before Play, control case | No | No | No / No | Yes |
| Playing | Yes | No | No / No | No |
| Paused | Yes | No | No / No | No |

This is an **unsaved-edit risk**. Closing and losing a real user’s file was never attempted. A presenter can see the edit, see a clean document and reasonably believe it is safe to leave.

[The editor is made read-only](../../CueFlow/Editor/OperatorWindowController.swift#L1069) while [the undo observer](../../CueFlow/Editor/OperatorWindowController.swift#L2151) advances change tracking before checking whether text changed. Source reconciliation is idle-only. The [existing clean-document test](../../CueFlowTests/OperatorFeatureTests.swift#L4790) exercises the editable case.

**Fix and pass condition.** Block a text undo *before* it consumes a locked operation, or apply that operation to the editable document with an explicit pending revision. Keep the immutable take intact. Preserve undo of pace and presentation style. Test menu, ⌘Z and Redo with typing, paste, style changes, countdown, pause, Stop, Save and reopen. A clean document must correspond to the saved source. Give undoable changes meaningful action names. [Apple’s Undo and redo guidance](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo) supports predictable reversal and clear command names.

### B02 · Calibration writes test text into the script

**Reproduced, high confidence.** On an idle document, choose Inspector → Present → Calibration Pattern…. It immediately replaces the script with arrows and “ABC 123”. The title gains Edited. On a disposable file an explicit `.autosaveInPlaceOperation` write followed by rereading the file recovered the pattern without the original words. Undo restored the in-memory editor and source. The experiment exercised the write path directly. It did not wait for macOS to schedule autosave.

The [button](../../CueFlow/Editor/OperatorControls.swift#L372) calls [calibration](../../CueFlow/Editor/OperatorWindowController.swift#L1201), which uses the same [source replacement](../../CueFlow/Documents/ScriptDocument.swift#L40) as a script edit. [Autosave](../../CueFlow/Documents/ScriptDocument.swift#L33) writes [the current source](../../CueFlow/Documents/ScriptDocument.swift#L62). The label suggests a viewing tool. The effect is a document edit.

**Fix and pass condition.** Present a temporary calibration layer with a clear **Done** action and Escape. Keep the operator’s script, selection, undo stack, revision, preferred pace and dirty state untouched. Exercise explicit Save, autosave, closing the test, changing displays and losing the display during calibration. Rereading the file must recover the original authored content. [Apple’s feedback guidance](https://developer.apple.com/design/human-interface-guidelines/feedback) treats potential data loss as consequential. A temporary pattern removes the danger and the need for a warning dialog.

### B03 · Other Fonts redirects formatting across windows

**Reproduced, high confidence.** In clean script A, choose Text → Other Fonts… and close the panel. In script B select text and choose Format → Bold, then Italic. B was key and its text stayed unchanged. A became edited. Its presentation style acquired `.SFNS-Medium` and then `.SFNS-MediumItalic`. In a control run Bold before opening the panel did change the editor selection.

[Other Fonts](../../CueFlow/Editor/ShortcutRecorder.swift#L38) assigns the shared font manager’s target to A. [Format commands](../../CueFlow/Application/AppDelegate.swift#L100) use that same manager. Closing the panel and switching windows left the target pointing at A. [Font resolution](../../CueFlow/Presentation/PresentationFont.swift#L9) subsequently tried to resolve the internal name.

**Fix and pass condition.** Scope the panel to an explicit presentation-font task. Restore normal responder routing on dismissal or key-window change. Persist a system design and weight for the system face. Repeat with two scripts, a closed A, two selections and Undo. Only the intended document and layer may change. Check saved RTF independently of reading style.

### B04 · The new document can prevent pausing the old take

**Reproduced, high confidence for local revision injection.** Play a nonempty script. Deliver a replacement through `ScriptDocument.replaceSource`, first with different words and then with an empty string. The old words kept moving. The locked editor showed the new text, then went blank. Pause reported “Type, paste or drop a TXT or RTF script to begin.” The session remained running and Load was disabled. This models a revision boundary without claiming an iCloud reproduction.

[The toggle](../../CueFlow/Editor/OperatorWindowController.swift#L606) checks mutable source before dispatching the nonvoice action. [Document changes](../../CueFlow/Editor/OperatorWindowController.swift#L1464) update the editor while [rendering](../../CueFlow/Editor/OperatorWindowController.swift#L942) continues from the snapshot. [Paragraph offsets](../../CueFlow/Editor/OperatorWindowController.swift#L2221) can now refer to different words. [The floating transport](../../CueFlow/Output/FloatingPrompterWindowController.swift#L907) also consults source.

**Fix and pass condition.** Dispatch Pause and Cancel Countdown first. Validate empty input only on creation of a new take. Show the active revision in the locked reading pane, or explicitly label the pending revision and withhold mismatched highlighting. Test empty, whitespace, shorter and longer revisions during countdown and playback. Pause, Resume and Stop must remain available. Load stays explicit and paused. Failed loads must preserve the existing take per [ADR 0001](../adr/0001-native-document-and-immutable-take.md).

### B05 · Space is unreliable immediately after Play

**Reproduced, high confidence.** Put the insertion point in the script and press the toolbar Play button. The editor became read-only and remained the first responder. Space sent through `NSApplication` left the take running. Clicking inside the preview and sending Space again still left it running. Playback → Play / Pause worked, including a synthetic ⌥⌘P key equivalent dispatched through the main menu. In Ready, a preview click followed by Space inserted a space in the script. On the single-display route, Space left the presented take paused. Escape did return it to preview.

[Buttons refuse first responder](../../CueFlow/Editor/NativeStudio.swift#L13). [The keyboard guard](../../CueFlow/Editor/OperatorWindowController.swift#L76) correctly protects editing, but [the viewport](../../CueFlow/Presentation/PrompterViewport.swift#L9) offers no corresponding focus handoff. The [tour](../../CueFlow/Editor/FirstRunTour.swift#L23) says clicking outside the text is enough.

**Fix and pass condition.** Give the stage a real keyboard focus target, visible ring and a menu route such as **Focus Preview**. Move focus there on a stage click and successful operator Play. Return focus and selection on Stop Take. Preserve literal spaces, navigation, text composition, Undo and system shortcuts in editable fields. Repeat with the stage, toolbar, inspector, Controls, a text selection, a numeric field and an app-local clicker. Keep the existing menu alternative ⌥⌘P. Do not add a global event monitor. [Apple’s keyboard guidance](https://developer.apple.com/design/human-interface-guidelines/keyboards) supports a predictable keyboard path through the interface.

### B06 · Cancel removes the current output

**Reproduced, high confidence on one display.** Present on the operator screen. Choose Present on the same display again, then cancel the confirmation. The harness supplied Cancel through the alert’s existing callback. The old window was already gone when confirmation ran. The session retained the snapshot, the toolbar still said Presenting, and the preview driver’s `authoritative` flag was false. This was a paused test. A live two-display handoff still needs testing.

[The menu handler](../../CueFlow/Editor/OperatorWindowController.swift#L2347) tears down output before [selection and confirmation](../../CueFlow/Editor/OperatorWindowController.swift#L1214). The old window’s normal close handler is disconnected.

**Fix and pass condition.** Make selecting the active destination a no-op. For a change, resolve the target, confirm if needed and prepare for handoff before retiring the current window. Cancel or preparation failure must leave the previous screen, selected display, one authoritative driver, anchor, toolbar and play state unchanged. On a genuine disconnect, retain the existing explicit recovery policy. [ADR 0005](../adr/0005-native-surfaces-commands-and-timing.md) defines the single-surface boundary.

## Make the first rehearsal work

### B07 · A new script contains the instructions

**P1 · S · Reproduced, high confidence.** The new editor contained 108 characters with the caret at the end. Typing kept the welcome and instructions. These are [real authored words](../../CueFlow/Documents/ScriptDocument.swift#L8), eligible for Save and Play. The [tour](../../CueFlow/Editor/FirstRunTour.swift#L8) repeats much of the same material. The [test](../../CueFlowTests/PolishTests.swift#L26) explicitly requires the prefix.

Use a blank document with an accessible placeholder, **Open Script…** and a deliberate **Try a Sample** action. Keep the replayable Help tour. A first paste must be the only content in the document and preview. Untouched placeholders must contribute zero words to Save, Play and duration. Update the test to distinguish a real sample from empty-state copy. [Apple’s onboarding guidance](https://developer.apple.com/design/human-interface-guidelines/onboarding) favors optional help close to the task.

### B08 · The stage can rehearse the previous text

**P1 · M · Reproduced, high confidence.** Select all in a new script and replace it with four paragraphs using the editor. The editor and document matched. After main-loop turns and a window capture, the stage still displayed the original welcome. Pressing Play finally brought it up to date. This differs from B04, where holding the old script during a take is intentional.

[The editor delegate](../../CueFlow/Editor/OperatorWindowController.swift#L1488) sets `replacingEditor` around a synchronous source notification. [The observer](../../CueFlow/Editor/OperatorWindowController.swift#L1464) skips idle rendering under that flag. The [launch diagnostic](../../CueFlow/Application/AppDelegate.swift#L234) directly replaces document content, bypassing this path.

Schedule one coalesced idle preview update after editing. Ignore obsolete revision and layout work, and hand Play the latest valid source even if an update is pending. Verify typing, paste, deletion to empty, rich-text edits, Undo, Redo, import and a rapid Play. No full layout work belongs in the display callback. Keep the [snapshot and timing contract](../adr/0002-playback-snapshot-and-rendering.md).

### B09 · Empty input can enter a locked take

**P1 · S · Reproduced, high confidence.** Delete the entire script. Play correctly asks for words. Floating opened a blank paused panel and locked the very editor needed to comply with that message. Enabling Timed Scrolling on empty input also left a paused lock and “Already at the end.” [Play](../../CueFlow/Editor/OperatorWindowController.swift#L618), [Timed Scrolling](../../CueFlow/Editor/OperatorWindowController.swift#L784) and [Floating](../../CueFlow/Editor/OperatorWindowController.swift#L1766) use different entry checks.

Share a single new-take eligibility decision across the toolbar, menus, inspector and shortcuts. Focus the editor or offer **Open Script…** on empty input. A rejected start must leave no take, window, microphone request or editing lock. Keep pause and recovery independent of this validation.

### B10 · The starting point can disappear at Play

**P1 · M · Reproduced, high confidence.** In Ready, Next Paragraph had zero measured paragraph positions. Scrubbing moved the preview to 110 points. Reverse then reported a direction change. Play began near zero, moving forward. In a separate 100-paragraph rehearsal a seek to paragraph 80 updated the take offset to 6,153 while the editor stayed at its original visible rectangle. The highlighted words were offscreen.

[Commands](../../CueFlow/Editor/OperatorWindowController.swift#L1550) and [scrubbing](../../CueFlow/Editor/OperatorWindowController.swift#L1812) operate on the current timeline. [Preparation](../../CueFlow/Playback/PlaybackSession.swift#L88) constructs a new one. [The highlight](../../CueFlow/Editor/OperatorWindowController.swift#L2221) updates an offset without revealing it.

Give Ready a deliberate **Start Here** action at the caret or paragraph, carry a text anchor through first measurement, and reflect the chosen direction. Disable any action that cannot work yet. During a take, reveal the current paragraph until the operator scrolls away. Offer **Return to Current Line** without moving output. Verify first and last paragraphs, blank lines, emoji, large type, reflow and a manual browse. Pair with the existing Find work in `cueglass-guhj`. [Apple documents ⌘F for document search](https://support.apple.com/en-us/102650).

## Make playback predictable

### B11 · Countdown cancellation leaves a number over the words

**P1 · S · Reproduced, high confidence.** Start a five-second countdown. Once 5 is visible, press the X in place of Play, then Stop Take. The model’s digit became nil, yet 5 remained over the script in Paused and again in Ready. The button also continued to announce “Play or pause · Space” during countdown.

[Pause and Stop](../../CueFlow/Playback/PlaybackSession.swift#L156) clear the model. [The driver](../../CueFlow/Playback/DisplayLinkDriver.swift#L27) can pause or invalidate the link before [the overlay](../../CueFlow/Presentation/PrompterViewport.swift#L112) receives another frame. Synchronize the overlay when leaving countdown, independent of a future tick. Give X the action **Cancel Countdown**. Test before the first tick, mid-countdown and on the last tick, including stop, sleep, handoff and disconnect. Inspect preview and live overlays directly.

### B12 · A failed timer can appear to measure forever

**P1 · M · Reproduced, high confidence.** Request one second for a 160-paragraph script. Once measurement finished, `measuring` was false and `timedDuration` was nil. The locked window still promised to set Timed Scrolling when ready and offered Resume. The solver had rejected the required pace above 240 lines/min. A short script showed the actual error yet remained locked. A valid 60-second request worked, but Play replaced its confirmation with “Playing” while the inspector still offered Enable.

[The request](../../CueFlow/Editor/OperatorWindowController.swift#L784) prepares a take first. [Deferred completion](../../CueFlow/Editor/OperatorWindowController.swift#L1031) catches the error and refreshes from [the previous message](../../CueFlow/Editor/OperatorWindowController.swift#L1132). [The solver call](../../CueFlow/Playback/PlaybackSession.swift#L286) also ends active voice following before it knows the result. That last transition is source evidence only.

Give the field a persistent, actionable error with a feasible time based on measured layout. For a failed first request, return to editable Ready. For an existing take, keep its position and explain any change of mode. Preserve manual microphone-stop guarantees. Show **Finish in 1:00**, the effective pace and **Turn Off** while active. Test immediate, delayed, canceled and stale completions, including reverse, end, speed change and a replacement script. The last valid request must own the status.

### B13 · Status text drives the wrong recovery action

**P1 · M · Reproduced and source, high confidence.** At the start while moving in reverse the window said to switch direction, yet offered Resume. Another toggle hit the same boundary. A layout edit in idle mode showed both Ready and “Paused for layout change”. Reverse reports turning timing off even when timing was already off.

[The footer](../../CueFlow/Editor/NativeStudio.swift#L155) chooses Restart or Resume by searching for “end” in a sentence. [Readout](../../CueFlow/Editor/OperatorWindowController.swift#L2068) and [color](../../CueFlow/Editor/NativeStudio.swift#L64) also compare English messages. [Style changes](../../CueFlow/Editor/OperatorWindowController.swift#L720) and [reverse](../../CueFlow/Playback/PlaybackSession.swift#L263) emit unconditional notices.

Derive the action, symbol, accessible name and localized copy from the same state. At start in reverse offer **Play Forward**. At end in forward offer **Restart**. Show a persistent direction when reversed. Keep Ready silent on layout edits. Test that changing a translated message cannot change the command (`cueglass-ie81`).

### B14 · A second script interrupts the first

**P1 · L · Reproduced, high confidence.** Play A, then request Play in B. B stayed idle and A paused with a request to stop the other take. In a separate run, preparing A through Timed Scrolling left it paused with no registered owner. B could start. There was no observation of two simultaneously running takes.

[Ownership arbitration](../../CueFlow/Playback/PlaybackSession.swift#L554) explicitly pauses the owner, and [a preparation test](../../CueFlowTests/OperatorFeatureTests.swift#L4524) expects cancellation of pending starts. [Timed preparation](../../CueFlow/Editor/OperatorWindowController.swift#L784) bypasses the ordinary claim.

Decide which prepared states reserve the session. A rejected request in B should identify A by document name and offer **Show Active Script**. Leave a running A uninterrupted unless the user explicitly switches. Preserve protection against delayed starts in either window. Retest preparation, running, paused, timer, close and a hidden operator. Record a new decision if the accepted ownership contract changes.

### B15 · Stop Presenting can resume a different window

**P1 · M · Reproduced, high confidence.** Start Floating, play, then open Camera Dock. The Dock correctly enters paused Ready. Choose Stop Presenting. The floating prompt returned, visible and running. [The menu](../../CueFlow/Editor/OperatorWindowController.swift#L2335) and [Escape](../../CueFlow/Editor/NativeStudio.swift#L206) use [the return path](../../CueFlow/Editor/OperatorWindowController.swift#L1273). A previously active fullscreen display can also be restored without another confirmation by that path.

This restoration is deliberate under [ADR 0012](../adr/0012-camera-dock-placement.md). The problem is the promise made by **Stop**. Separate **Return to Floating and Resume** (or the actual saved destination and state) from **Stop Presenting**, which should leave a paused local preview at the current word. Keep **Stop Take** as the separate way to release editing. Specify Escape and the close button consistently. Changing exit behavior requires a new ADR. Test all three entry surfaces with both prior play states and a missing return display.

### B16 · A paused microphone can look like a closed one

**P1 · M · Simulated UI and source, high confidence for clipping, medium for operator interpretation.** A spoken pause keeps recognition available for commands. A suspended session can have a closed microphone. [The coordinator](../../CueFlow/Voice/VoiceFollowCoordinator.swift#L309) groups both for controls. [The explanatory copy](../../CueFlow/Editor/OperatorWindowController.swift#L928) places the microphone distinction last. [The footer](../../CueFlow/Editor/NativeStudio.swift#L120) allows one line.

With the real command-paused string injected into the view state, 1002 pt showed “Paused · say ‘CueGla…” and 1280 pt cut off the second wake phrase. Neither exposed “microphone active for commands” in the footer. This measured text layout only. No speech model, microphone, permission or live recognition was exercised.

Keep **Mic on · Commands only** or **Mic off** visible before secondary instructions, with a stable Stop action. Let the explanation wrap or move to help. Verify the operator, Controls and VoiceOver as the state changes, including device loss and manual takeover. Preserve [spoken transport semantics](../adr/0008-spoken-follow-voice-transport.md) and [microphone continuity](../adr/0013-microphone-continuity-and-catch-up.md).

## Follow Mac conventions

### B17 · The shortcut sheet has no clear way out

**P1 · S · Reproduced, high confidence.** Open Playback → Record Shortcut… for Play / Pause. There is no visible Cancel action. Escape was treated as a reserved shortcut, kept the sheet open and put the error in the dimmed parent. ⌘. was saved as a binding. The recorder’s in-process accessibility role was `AXUnknown` with no label. The panel was constructed as closable but the presented sheet exposed no close button in this run.

[The drawn recorder](../../CueFlow/Editor/ShortcutRecorder.swift#L23) captures key equivalents before [the sheet](../../CueFlow/Editor/ShortcutRecorder.swift#L50) can dismiss. Use a labeled recorder, an inline conflict message naming the other command, **Cancel** and an explicit **Save**. Escape must always dismiss without writing. Test success, invalid key, conflict, keyboard-only dismissal, cancel after a valid candidate and return of focus. [Apple’s sheets guidance](https://developer.apple.com/design/human-interface-guidelines/sheets) describes a visible way to leave without accepting changes.

### B18 · The keyboard, menus and clicker disagree

**P1 · M · Reproduced and source, high confidence for app routing.** Three different definitions of a command are visible to the operator.

| Test | Observed result | Desired contract |
| --- | --- | --- |
| Assign K to Play / Pause | [Binding](../../Packages/CueFlowCore/Sources/CueFlowCore/CommandMap.swift#L52) removes Space, B and period together. Toolbar help updates, while [Dock](../../CueFlow/Output/FloatingPrompterWindowController.swift#L916) and [tour](../../CueFlow/Editor/FirstRunTour.swift#L23) still teach Space. | List aliases individually. Let the user add or replace one binding and see exactly what will stop working. |
| Check key conflicts | Binding validation accepted ⌘B, ⌘I, ⌘F, ⌥⌘R, ⌥⌘K and ⌃⌘I in isolation. Some collide with shipped commands, others with expected Mac actions. [Camera Dock](../../CueFlow/Application/AppDelegate.swift#L129) uses ⌥⌘D. | Protect menu equivalents, Escape, common editing and system shortcuts. Apple assigns ⌥⌘D to the Dock and ⌥⌘F to search-field focus. Actual OS interception depends on configuration and was not tested. [Mac keyboard shortcuts](https://support.apple.com/en-us/102650). |
| Configure a five-line fine step | [Menu Faster](../../CueFlow/Application/AppDelegate.swift#L211) added 1 line/min. [The routed command](../../CueFlow/Editor/OperatorWindowController.swift#L1555) added 5. | One command implementation and one definition of the step for keyboard, menu and Controls. |

Generate tooltips, shortcut hints, accessible help and menu equivalents from one registry. Test remap, reload, reset, existing clickers and two open windows. Keep ordinary typing and macOS shortcuts available under [ADR 0005](../adr/0005-native-surfaces-commands-and-timing.md).

### B19 · Menus advertise unavailable or duplicate actions

**P1 · M · Reproduced, high confidence for routing, medium for exact shipping menu layout.** In the isolated Local process with an active document, File → Save to iCloud…, Request iCloud Download and Refresh iCloud Status were visible and enabled with an empty container identifier. [Delegate validation](../../CueFlow/Application/AppDelegate.swift#L158) hides them if the delegate owns the item. The responder chain chose [the window controller](../../CueFlow/Editor/OperatorWindowController.swift#L2361). [The existing test](../../CueFlowTests/PolishTests.swift#L34) assigns the delegate explicitly.

With document types present in the harness, File also contained two enabled, nonalternate Open Recent items, one [custom](../../CueFlow/Application/AppDelegate.swift#L76) and one supplied at runtime. Verify the latter on the installed product before removing anything. View said Show Inspector with the inspector already open. Stop Presenting was enabled while idle. Stop Take was offered with no take.

**Fix and pass condition.** Omit unconfigured commands at construction or make target and validation consistent. Use one recent-documents menu with disambiguated names. Reflect Show/Hide and enablement from actual window state. Test the live menu after launch, window changes, panel activation, no documents, and configured versus Local builds without changing item targets in the test. Keep Save a Copy reachable for rejected disk revisions. [Apple’s menu bar guidance](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar) favors standard organization and accurate command state.

### B20 · Present has several meanings

**P1 · M · Source and captures, high confidence.** The toolbar opens [a destination menu](../../CueFlow/Editor/OperatorWindowController.swift#L2317). Playback → Present [toggles selected-display output](../../CueFlow/Application/AppDelegate.swift#L213). View holds Floating and Dock. In [the inspector](../../CueFlow/Editor/OperatorControls.swift#L328), Surface → Present can immediately cover a screen, while Display can change the next destination. “Preview while presenting” [changes reflection and guide parity](../../CueFlow/Editor/OperatorWindowController.swift#L1140), even though preview is already visible.

Use a single **Present** menu for **On Display → [name]**, **Floating Window**, **Camera Dock** and **Stop Presenting**. Use identical actions in the toolbar and menu bar. Distinguish live and next destinations wherever both exist. Label the toggle **Match output mirroring and guide**. Check every entry route, disconnected targets, same-screen confirmation and preview-only rehearsal.

### B21 · The sharing warning is easy to miss

**P1 · S · Captured and source, high confidence for placement.** Launch Camera Dock from the toolbar with the Text inspector open. The Dock appears. The operator can remain on Text without seeing the recording warning. [The disclosure and first-use explanation](../../CueFlow/Editor/OperatorControls.swift#L378) are conditional on the Present tab and an active Dock.

Put a brief first-use explanation at the exposure point, before the prompt appears on a potentially shared display. Use **This prompt may appear in full-screen shares and recordings.** Offer **Open Camera Dock** and **Cancel**. Keep a concise reminder near the live destination and an easy way to rehearse on the operator display. Avoid repeating an interruption on every launch. Test a collapsed inspector, keyboard invocation and a simulated full-display sharing task. Actual capture behavior remains open in `cueglass-p2p8`. Make no promise of invisibility.

## Make the window readable and operable

### B22 · A readable editor can feed almost invisible output

**P1 · M · Reproduced, high confidence.** Supply attributed text with black ink. Choose Preserve Source on the dark background. The editor stayed legible. The prompt was nearly black on black. The app correctly computed a 1.1:1 warning, yet its Text color control still accepted a new color that did not change those words. The warning sat under Colors, away from the stage, and is easy to miss outside Text.

[Presentation styling](../../CueFlow/Presentation/PresentationBuilder.swift#L12) preserves authored ink in this mode. [Aid updates](../../CueFlow/Presentation/PrompterViewport.swift#L122) apply foreground changes only in Normalized mode. [The inspector](../../CueFlow/Editor/OperatorControls.swift#L142) disables some font controls while leaving Text color available.

Expose the conflict near the preview. Offer **Use High-Contrast Text** as an explicit display-only override that preserves emphasis, source fonts and authored RTF. Disable or explain ineffective color controls. Test mixed-color imports, light and dark appearance, transparent panels and varied backdrops. Retain the actual-opacity warning and user control.

### B23 · Keyboard and accessibility paths need equivalent actions

**P1 · M · Native accessibility inspection and source, high confidence for exposed properties.** The following is an in-process inspection, including linked title elements, in a paused window and Controls. VoiceOver speech and full keyboard traversal still need independent checks.

| Region | Observed | Acceptance check |
| --- | --- | --- |
| [Script and lock](../../CueFlow/Editor/NativeStudio.swift#L77) | Named editor, locked group and Stop Take button. A second text area lacked a label. | Distinguish editable script from read-only prompt. Avoid reading the entire duplicate script on focus. |
| [Clock and progress](../../CueFlow/Editor/NativeStudio.swift#L31) | Values, units and clock labels were separate static elements. The drawn bar exposed no progress indicator in the walk. | Expose elapsed, remaining, pace and progress with values and units. Announce state transitions once. Avoid reading every frame. |
| [Pace](../../CueFlow/Editor/NativeStudio.swift#L110) | The slider had a descriptive label. The numeric field exposed 30.0 without label, title or linked title. Inspector size, colors and timing did have linked titles. | Name the field “Speed in lines per minute”. Read the effective limit separately. Hide redundant decorative speed icons from the accessibility tree. |
| [Toolbar](../../CueFlow/Editor/NativeStudio.swift#L13) and [Controls](../../CueFlow/Output/ControlPanelController.swift#L122) | Play could not become a key view in the current configuration. Controls exposed −10, −1, +1, +10 without units. Its step buttons and slider opt out of focus. | Provide a visible keyboard path to each transport action and step. Include direction and amount in spoken labels. Announce Play, Pause or Cancel Countdown as applicable. |
| [Tour](../../CueFlow/Editor/FirstRunTour.swift#L68) and [recorder](../../CueFlow/Editor/ShortcutRecorder.swift#L23) | The tour deliberately leaves focus in the editor. Its buttons explicitly opt out of focus. The drawn recorder has no accessible prompt. | Offer keyboard Next, Back, Skip and Escape without hijacking typing. Traverse the sheet, hear errors and return to the invoking control. Retest T4 in `cueglass-tzn2` and `cueglass-npxy`. |

Keep the existing semantic labels, Reduce Motion and Reduce Transparency paths, and Increase Contrast guide. Use [Apple’s accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility) and verify with users of assistive technology. A property walk cannot establish spoken order, comprehension or physical access.

### B24 · A narrower window can show a larger prompt

**P1 · M · Captured, high confidence.** Three sizes in a launched DebugLocal app, in both appearances. Values are points, measured on this display with a prepared 16∶9 script. The preview preserved its aspect ratio throughout.

| Window | Editor | Stage pane | Actual preview | Inspector | Result |
| --- | ---: | ---: | ---: | --- | --- |
| 1280 × 800 | 420 | 579 | 547 × 308 | 280 | Caption fits. Playback controls sit well below the image. |
| 1002 × 800 | 320 | 421 | 389 × 219 | 260 | “shown unmirrored” is cut to “sho…”. A large gap separates the prompt from Speed. |
| 980 × 640 | 420 | 559 | 527 × 296 | Collapsed | More words are readable at a glance than at 1002. The caption fits again. |

[The one-line caption](../../CueFlow/Editor/OperatorWindowController.swift#L459) puts mirroring last. [Pane balancing](../../CueFlow/Editor/OperatorWindowController.swift#L2207) favors three columns when they just fit. Reopening the inspector [can enlarge the window](../../CueFlow/Editor/OperatorWindowController.swift#L2179).

Protect the state first. Put **Local Preview · Unmirrored** ahead of dimensions. Move implementation detail such as “exact present layout, scaled” to Help. Offer a focus view and adapt the inspector to the space needed for a legible preview. Group pace with the preview while retaining the true output aspect and line breaks. Test long display names, changed window sizes and inspector restoration with a stable text anchor. [Apple’s split-view guidance](https://developer.apple.com/design/human-interface-guidelines/split-views) supports resizable panes.

### B25 · Hiding controls also hides recovery information

**P2 · S · Reproduced with simulated inactivity, medium confidence for day-to-day impact.** With Hide controls while playing enabled, [the inactivity path](../../CueFlow/Editor/OperatorWindowController.swift#L2115) hides the toolbar and fades the entire footer and Controls window to 8% opacity. Switching the setting off programmatically with a stationary pointer left them in that state on the next tick. Pointer movement and routed transport commands can restore them. The same footer carries microphone and revision notices.

Restore immediately on preference change, keyboard focus and critical state change. Keep critical notices, live destination and a discoverable exit legible. Verify via keyboard alone, Reduce Motion, an inactive operator and pause. [Apple’s toolbar guidance](https://developer.apple.com/design/human-interface-guidelines/toolbars) calls for recoverable controls in distraction-free experiences.

### B26 · Floating click-through also disables Camera Dock’s mouse controls

**P1 · S · Reproduced, high confidence for window state.** Enable Click-through while playing in the [Floating Window section](../../CueFlow/Editor/OperatorControls.swift#L472). Play in Floating, switch to Camera Dock and play again. The Dock window’s `ignoresMouseEvents` flag changed from false in Ready to true during playback and back to false on pause. Close, Pause and Adjust were still drawn, and the view exposed three accessibility children. With the setting off, the same playing Dock accepted mouse events. The probe checked the actual window flag and image. It did not click through to another app.

[Refresh](../../CueFlow/Editor/OperatorWindowController.swift#L1090) applies the preference to the shared floating controller, including Dock. Keep a Floating preference scoped to Floating. If Dock should offer click-through, make it an explicit Dock option and keep a usable mouse target for recovering control. Verify both directions of handoff over a disposable background window, the visible control strip, app-local keys and the separate Controls panel.

### B27 · Importing several scripts loses the names that distinguish them

**P2 · M · Reproduced for imports, source for drop behavior.** The document controller imported “Opening remarks.txt” and “Audience questions.rtf” into separate unsaved documents. The model kept each basename. The windows said “Untitled 2” and “Untitled 3”, both with the subtitle “On This Mac”. This is particularly confusing when choosing between scripts before a take. A separate [drop handler](../../CueFlow/Editor/OperatorWindowController.swift#L248) accepts file URLs and opens only the first.

The [imported document](../../CueFlow/Documents/ScriptDocument.swift#L159) correctly stays separate from its original. Both original files were byte-for-byte unchanged after writing native copies. Reopening the copies preserved the emoji, blank line, accented text and the RTF sample’s bold run. These checks used document APIs, without presenting the Open panel or performing a physical drag.

Keep unsaved copies distinct from their source. Expose “Opening remarks — Imported” in the window and suggest the basename on first Save. Open all valid dropped files or visibly explain the single-file limit. Test duplicate basenames, a mix of supported and unsupported files, cancel and a second script while the first plays.

### Presentation refinements

These six **advisory** recommendations keep the existing Mac visual vocabulary. Prioritize A01, then A02 and A03. A04–A06 can follow.

| ID | Evidence | Proposed refinement |
| --- | --- | --- |
| A01 | [The 10 pt footer](../../CueFlow/Editor/NativeStudio.swift#L172) is difficult to read. A sampled light-mode frame yielded roughly **2.6:1** for its brightest hint pixels against the stage. | Use a stronger semantic foreground and larger text for useful shortcuts. Apple lists 13 pt as the macOS default and 10 pt as the minimum. The minimum needs enough contrast. [Typography](https://developer.apple.com/design/human-interface-guidelines/typography) and [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility). |
| A02 | [Stage readout](../../CueFlow/Editor/NativeStudio.swift#L31) and [Controls](../../CueFlow/Output/ControlPanelController.swift#L105) mix small captions, “−00:30 left”, LPM and approximate WPM. | Lead with **30 lines/min** and **0:30 remaining**. Keep a stable, monospaced clock. De-emphasize the estimate and explain it on demand. |
| A03 | [Floating](../../CueFlow/Output/FloatingPrompterWindowController.swift#L865) shows a full-width opacity slider next to a small X, close to title-bar controls, and says Resume before the first play. | Use a compact, labeled opacity control with a percent. Give Play, Pause and the exit distinct space. Use the same verb as the operator. Check the grab area over both bright and dark windows. [Apple’s panel guidance](https://developer.apple.com/design/human-interface-guidelines/panels). |
| A04 | [Welcome copy](../../CueFlow/Editor/FirstRunTour.swift#L8) says “Show it to your audience” and invites dropping onto the whole window. [The registered drop area](../../CueFlow/Editor/OperatorWindowController.swift#L412) is the editor. | Try **Put the words near your camera** and **Drop a TXT or RTF file into the script**. Describe a lock that lasts through pause. Mention Stop Take to edit. |
| A05 | [Inspector terms](../../CueFlow/Editor/OperatorControls.swift#L121) include Normalized, Preserve Source and Panel opacity. [Floating settings](../../CueFlow/Editor/OperatorControls.swift#L455) also use Opacity. | Use **Use prompt style**, **Keep script formatting**, **Text background opacity** and **Window opacity**. Show which settings are saved with the script. |
| A06 | [Local](../../CueFlow/Resources/Info.plist#L17) and [App Store](../../Configuration/Info-AppStore.plist#L17) metadata both supply “CueGlass prototype” as the copyright line. The harness displayed this text in the standard About panel. | Remove the prototype wording before distribution. Use a verified attribution or omit that line. Retain the native About panel, product name, version and build. |

## A simpler operator window

The following is a proposal for evaluation. It changes no accepted behavior by itself.

**One document, one take, one destination.** Keep the native unified toolbar, resizable editor, dark stage, real Controls panel and collapsible inspector. The useful visual hierarchy is the current line first, Play or Pause second, and the destination and time close by. Preserve app-local keyboard handling, TextKit 2 layout, the shared host-time timeline and [lines per minute](../adr/0004-lines-per-minute-direction-and-schema.md). Changing the rendering engine would leave most of the problems above intact.

| Area | Put within immediate reach | Show on demand |
| --- | --- | --- |
| Document | Title, editable script, Find, Start Here, word count and estimated reading time before Play | Source formatting, import warnings, Versions and Save a Copy |
| Toolbar | Previous paragraph, Play or Pause, Next paragraph, Stop Take during a take, Present menu and inspector | Restart, Reverse, secondary commands and shortcut help |
| Stage | Local Preview or live destination, mirror state, prompt, guide, active mode, elapsed and remaining time, pace | Dimensions, calibration and an explanation of the effective speed limit |
| Inspector | **Appearance**, **Playback**, **Presentation**. Show the active mode and destination first. | Voice setup only when requested, Camera Dock placement for Dock, window controls for Floating, display and mirror setup for glass |
| CueGlass → Settings… | ⌘, for shortcut assignments, preferred step sizes, hide behavior and durable operator defaults | Keep speed, typography and placement adjustments near the actual rehearsal. [Apple’s Settings guidance](https://developer.apple.com/design/human-interface-guidelines/settings). |

Today, [operator preferences](../../CueFlow/Editor/ShortcutRecorder.swift#L77), [the selected inspector tab](../../CueFlow/Editor/OperatorControls.swift#L34) and [per-document reading settings](../../CueFlow/Documents/ScriptDocument.swift#L50) have different lifetimes. Avoid changing another open window’s inspector when an operator is setting up the next script. Indicate whether an adjustment affects this script, this display or future sessions.

### Control vocabulary to test

| State | Primary action | What the operator can rely on |
| --- | --- | --- |
| Empty | Open Script… or paste | No sample text is saved. No microphone or presentation starts. |
| Ready | Play, or Start Here | The displayed text and start line are the ones that will run. Preview works without a screen choice. |
| Preparing / countdown | Cancel Start | Cancellation ends pending starts, clears digits and reports where control returned. |
| Playing | Pause | Stops motion at the guide immediately, even with a pending document change. |
| Paused | Resume | Stays on the same revision. Stop Take releases editing. Load Latest is deliberate and paused. |
| At either boundary | Restart or Play Forward | Action moves away from the boundary. |
| Presenting | Stop Presenting | The proposed explicit stop leaves a paused local preview. A separate return action names any destination that will resume. |

### Where CueGlass could stand out

1. **Rehearse one sentence again.** Find a phrase, place it on the guide and rehearse from there. After an interruption, return to that line in one action without editing the file. Preserve a temporary rehearsal mark through layout changes and surface swaps. Distinguish it from a saved script annotation.
2. **Answer “will this fit?” before recording.** Once layout is measured, show an approximate duration at the chosen pace. In Finish In mode show a feasible time range, the new pace and the consequence of switching modes. Keep estimates visibly approximate during voice following or incomplete measurement.
3. **Make a camera check fast.** Use the temporary calibration layer for left/right orientation, guide position, estimated visible lines and a high-contrast sample. Offer a quick rehearsal with the destination named. Keep time, notices and private controls off the clean glass output.

### Delivery sequence

| Pass | Scope | Exit criterion |
| --- | --- | --- |
| 1 · Protect work | B01–B06, B11, B17 | Undo and Save agree, calibration is temporary, wrong windows stay untouched, pause and cancel work from every entry point. |
| 2 · First rehearsal | B07–B10, B12–B13, B22, B27, A01–A02 | Paste a new script, choose a passage and rehearse it with correct words, visible controls and a feasible duration. |
| 3 · On-air operation | B14–B16, B18–B21, B23–B26, A03–A06 | Keyboard-only and assistive-technology runs can change destination, identify microphone state and recover without surprise motion. |

Include keyboard, appearance and accessibility checks in every pass. Decide the meaning of Dock return and cross-document handoff before changing their tests. Record a new ADR for any superseded contract. Preserve the earlier ADRs as history.

## Evidence and retest plan

### What ran

The review combined code tracing, Axiom’s macOS, design and accessibility audit procedures, Apple’s linked Human Interface Guidelines and the repository’s [implementation status](../IMPLEMENTATION_STATUS.md), [manual plan](../MANUAL_TEST_PLAN.md) and [design history](README.md). Observations apply to commit `1e3f8107b5aff4c0685079210fc11592544078c0` on macOS 27.0.1, arm64, Xcode 27.2, one 2560 × 1440 display. Deployment target is macOS 14. Follow Voice is conditional on macOS 26+ and device capability.

The baseline commands below ran through the Axiom build wrapper. Both exited 0. The core suite passed **139 tests in 12 suites**. DebugLocal passed **192 tests in 6 suites** with `TEST SUCCEEDED`. These results establish a baseline. The observations above came from additional probes outside those suites.

```sh
swift test --package-path Packages/CueFlowCore --scratch-path .build/ux-noxv/core

TEST_RUNNER_CUEFLOW_EPHEMERAL=1 CUEFLOW_EPHEMERAL=1 xcodebuild \
  -project CueFlow.xcodeproj -scheme CueFlow -configuration DebugLocal \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/ux-noxv/Xcode \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

- **App windows.** Three launches of the existing [DEBUG visual check](../../CueFlow/Application/AppDelegate.swift#L223) produced 18 WindowServer captures, with key, visible windows. Text and Present used light appearance. Playback used dark. Each launch exercised three sizes in Ready and Paused. The diagnostic injects five paragraphs and sets the frame. It does not represent a default new document.
- **Interaction probes.** A separate local process linked the built app’s debug library, used the actual controllers, windows, menus and delegates, and passed synthetic input through AppKit or called actions directly. The process used a separate bundle ID, ephemeral preferences and disposable scripts. The menu check included the app’s document types with handler ranks set to None in the harness. File rereads, window captures, responder checks and model comparisons are differentiated in each finding. No global events or changes to privacy settings were required.
- **Readability.** For A01 the hint area of the 1280 × 800 light Ready window was sampled at x 437–736, y 769–784 from the top left. Profile-converted sRGB samples were approximately (90,90,90) and (22,22,24). Their relative luminance ratio is about 2.6:1. These are antialiased screenshot pixels on one display. Recheck resolved colors, actual text size, contrast settings and backgrounds before making a compliance claim. Apple’s [accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility) lists 4.5:1 for text up to 17 pt.
- **Limits.** In-process accessibility properties were available. An independent external accessibility walk lacked authorization. No spoken VoiceOver session, physical clicker, optical glass, real microphone, screen-share recording, mixed-display lifecycle, signed cloud sync, macOS 14 runtime, long-duration profiling or end-user research was performed. The simulated microphone view tested layout only. The sharing warning concerns placement, independent of capture results.

### How long Play takes to respond

The timing question here is whether a presenter can quickly start or cancel a read after pasting a script. In the isolated DebugLocal process, the editor received a repeated ten-word sentence with different paragraph breaks. Each shape had a 500-word warm-up and three trials at each size. The table gives **median milliseconds from dispatching Play to the session reporting Running**. It excludes typing, menu handling and waiting for a visible frame. The last column measures how long the initial Play call occupied the main thread before returning at 100,000 words.

| Paragraph shape | 1,000 words | 10,000 words | 100,000 words | Initial call at 100,000 |
| --- | ---: | ---: | ---: | ---: |
| 10 words each | 32.1 | 107.9 | 567.4 | 100.0 |
| 100 words each | 12.2 | 72.3 | 412.8 | 116.7 |
| Entire script in one paragraph | 6.6 | 38.3 | 320.6 | 320.6 |

The dense stress case finished sooner overall but returned no control to the caller until preparation completed. At 100,000 words, the short-paragraph case spread work across 157 chunks on the final pass. Output smoothness and actual keyboard latency need separate measurements.

[Rendering makes two deliberate passes](../../CueFlow/Editor/OperatorWindowController.swift#L1009) to settle TextKit geometry. Each [measurement](../../CueFlow/Presentation/PrompterViewport.swift#L166) also computes paragraph starts and splits the entire string on whitespace before limiting each chunk to 64 fragments. A separate nine-run check timed that same split expression at 81.2–106.2 ms for 100,000 words. The two passes need layout, but the word count is independent of geometry. Test reusing word count and paragraph starts for identical immutable text. Avoid adding this work to each keystroke when addressing B08. Verify correctness across source changes and measure ReleaseLocal before choosing an optimization.

**Scoped profile.** Axiom’s performance and tools procedures informed a local `xcprof record --preset cpu --attach <probe-pid> --time-limit 8s --no-prompt` capture of repeated Play/Stop cycles on the single-paragraph stress case. The Deferred trace ran for 8.82 seconds and `xcprof analyze` reported 32,020 CPU samples. The Hangs instrument counted zero hangs and listed 31 shorter events. The main thread accounted for 99.78% of sampled CPU weight during this deliberately busy loop.

| Trace evidence | Result and limits |
| --- | --- |
| CPU and Hangs | Available. A named closure in `PrompterViewport.measure` in `CueGlass.debug.dylib` had 3.77% inclusive and 0.04% self cycle share (approximately 360 ms and 4 ms respectively as estimated by the tool). |
| Symbol resolution | Some frames remained unnamed even with a matching app-library dSYM. The named closure alone cannot establish the main bottleneck. Timing the split separately supplied independent evidence. |
| Other instruments | Network and SwiftUI were absent. Memory and energy were not exportable through this analysis. This CPU capture provides no findings about them. |

The local trace is in `.build/ux-noxv/profile/play-stop.trace`. None of these debug trials establish production start time, sustained scroll performance or the long-run hardware gate.

### Retest with presenters

Use synthetic scripts. Record unprompted success, time to the first correct line, mistaken starts, unintended exposure, lost position, recovery time and requests for help. These are proposed checks for a future session.

| Task | What to ask the participant | Passing observation |
| --- | --- | --- |
| First use | “Paste this introduction and read the first paragraph.” | Only the supplied words appear. The participant can pause and return to editing without opening Help. |
| Pickup | “Start at paragraph 80, pause on the named word, make the text larger and read it again.” | The target stays within one line of the guide after reflow. No return to paragraph 1. |
| Time limit | “Fit the script into an impossible slot, then choose a feasible time.” | The participant can explain the constraint, correct the time and identify the active mode without guessing. |
| Live handoff | “Switch from Floating to Dock, then stop presenting. Cancel a second display change.” | The participant predicts what remains on screen. No unrequested motion or lost destination. |
| Recovery | “A second script arrives. Pause, check the version, correct a phrase and save.” | The original take remains controllable. The file reopened from disk matches the operator’s intended edit. |
| Access | “Repeat without a pointer, then with your usual assistive technology.” | No unreachable action, stuck sheet or unexplained readout. State changes are perceivable without depending on color. |

Run with a first-time solo presenter, a frequent remote presenter and an operator reading for someone else. Include accessibility users directly. Compare the same tasks on an external glass rig and a laptop. Keep `cueglass-feeg`, `cueglass-c1kt`, `cueglass-p2p8` and `cueglass-ykl0` open for their respective physical, performance, capture and cloud evidence. No MVP acceptance gate is closed by this audit.
