import AppKit
import CueFlowCore
import Testing

@testable import CueFlow

@Suite(.serialized) @MainActor
struct OperatorAuditTests {
  init() { _ = NSApplication.shared }

  private func makeOperator(_ text: String = "Opening line\nSecond line\nLast words")
    -> OperatorWindowController
  {
    let doc = ScriptDocument()
    doc.fileType = ScriptDocument.nativeType
    doc.source = NSAttributedString(string: text)
    let c = OperatorWindowController(
      document: doc,
      voiceCapabilityOverride: .init(majorVersion: 14, speechTranscriberAvailable: false))
    doc.addWindowController(c)
    c.confirmPresentation = { _ in .alertFirstButtonReturn }
    c.session.clock = { 0 }
    c.state.countdown = 0
    c.authoritative.driver = nil
    return c
  }

  private func settle(_ controller: OperatorWindowController) async {
    for _ in 0..<2000 {
      await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
      }
      if !controller.session.measuring { return }
    }
    Issue.record("Layout did not settle")
  }

  @Test func sourceUndoRemainsAvailableAfterStop() async throws {
    let c = makeOperator()
    defer { c.close() }
    let doc = c.script
    let saved = try doc.data(ofType: ScriptDocument.nativeType)
    let original = doc.source.string
    let undo = try #require(doc.undoManager)
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    c.editor.insertText("New text. ", replacementRange: NSRange(location: 0, length: 0))
    c.editor.breakUndoCoalescing()
    undo.endUndoGrouping()
    let edited = "New text. " + original
    #expect(doc.isDocumentEdited && doc.hasUnautosavedChanges)
    c.state.countdown = 5
    c.toggle()
    #expect(c.session.state == .countingDown)
    for target in [PlaybackSession.State.countingDown, .paused, .running] {
      #expect(c.session.state == target)
      #expect(!undo.canUndo)
      undo.undo()
      #expect(doc.source.string == edited)
      #expect(doc.isDocumentEdited && doc.hasUnautosavedChanges)
      #expect(c.session.snapshot?.attributed.string == edited)
      if target != .running {
        c.state.countdown = 0
        c.toggle()
      }
    }
    c.stop()
    #expect(undo.canUndo)
    undo.undo()
    #expect(doc.source.string == original)
    #expect(!doc.isDocumentEdited)
    c.toggle()
    #expect(!undo.canRedo)
    undo.redo()
    #expect(doc.source.string == original)
    c.stop()
    undo.redo()
    #expect(doc.source.string == edited)
    let disk = ScriptDocument()
    try disk.read(from: saved, ofType: ScriptDocument.nativeType)
    #expect(disk.source.string == original)
    try disk.read(
      from: doc.data(ofType: ScriptDocument.nativeType), ofType: ScriptDocument.nativeType)
    #expect(disk.source.string == edited)
  }

  @Test func calibrationEstimatesLinesForTheDestination() {
    let c = makeOperator()
    defer { c.close() }
    let advance = PresentationFont.lineAdvance(c.state.style)
    c.session.logicalSize.height = 6.5 * advance
    c.calibration()
    #expect(c.calibrationLineEstimate == 6)
    c.session.logicalSize.height = 3.25 * advance
    #expect(c.calibrationLineEstimate == 3)
    c.state.style.lineHeightMultiplier *= 1.5
    #expect(c.calibrationLineEstimate == 2)
    c.session.logicalSize.height = advance
    #expect(c.calibrationLineEstimate == 0)
    c.endCalibration()
  }

  @Test func calibrationCannotBeWrittenIntoTheDocument() throws {
    let c = makeOperator()
    defer { c.close() }
    let selection = NSRange(location: 2, length: 4)
    c.editor.setSelectedRange(selection)
    let doc = c.script
    let original = doc.source.string
    let revision = doc.revision
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .appendingPathExtension("cueflow")
    defer { try? FileManager.default.removeItem(at: file) }
    c.calibration()
    #expect(doc.source.string == original)
    #expect(doc.revision == revision)
    #expect(doc.undoManager?.canUndo == false)
    #expect(c.editor.selectedRange() == selection)
    #expect(!doc.isDocumentEdited)
    try doc.write(
      to: file, ofType: ScriptDocument.nativeType, for: .autosaveInPlaceOperation,
      originalContentsURL: nil)
    let copy = ScriptDocument()
    try copy.read(from: file, ofType: ScriptDocument.nativeType)
    #expect(copy.source.string == original)
    #expect(!c.preview.reflection.calibrationTarget.isHidden)
    let display = try #require(c.displayProvider().first)
    let originalSize = c.session.logicalSize
    c.presentOnDisplay(display.selectionKey) { _ in .alertFirstButtonReturn }
    #expect(c.output?.reflection.calibrationTarget.isHidden == false)
    #expect(c.session.snapshot == nil)
    c.handleAvailableDisplayIDs([])
    #expect(!c.state.calibrating)
    #expect(c.output == nil)
    #expect(c.session.logicalSize == originalSize)
    #expect(c.editor.selectedRange() == selection)
    #expect(!doc.isDocumentEdited && doc.revision == revision)
    #expect(doc.undoManager?.canUndo == false)
    #expect(c.authoritative.text.string == original)
  }

  @Test func emptyStartsLeaveTheScriptEditable() throws {
    let c = makeOperator(" \n \t")
    defer { c.close() }
    for action in [
      c.toggle, c.showFloating, c.showCameraDock,
      { c.enableTimedScrolling(seconds: 30) },
      {
        c.showOutput { _ in
          Issue.record("Unexpected screen confirmation")
          return .alertSecondButtonReturn
        }
      },
    ] {
      action()
      #expect(c.editor.isEditable && c.session.state == .idle)
      #expect(c.session.snapshot == nil && c.floating == nil && c.output == nil)
      #expect(c.window?.firstResponder === c.editor)
      #expect(PresentationCoordinator.shared.owner !== c)
    }
  }

  @Test func choosingPresentationFontsDoesNotCaptureOtherEditors() throws {
    let a = makeOperator()
    let b = makeOperator("Second document")
    defer {
      b.close()
      a.close()
    }
    let original = a.state.style
    let manager = NSFontManager.shared
    let previous = manager.target
    a.otherFonts()
    #expect(manager.target as AnyObject? === previous as AnyObject?)
    if let sheet = a.window?.attachedSheet { a.window?.endSheet(sheet, returnCode: .cancel) }
    manager.fontPanel(false)?.close()
    b.window?.makeFirstResponder(b.editor)
    b.editor.setSelectedRange(NSRange(location: 0, length: 6))
    #expect(manager.target as AnyObject? !== a)
    #expect(a.state.style == original)
    #expect(!a.script.isDocumentEdited)
    manager.target = previous
  }

  @Test func aPendingEmptyRevisionCannotBlockTransport() throws {
    for countdown in [0, 5] {
      let c = makeOperator()
      defer { c.close() }
      c.state.countdown = countdown
      let original = c.script.source.string
      c.toggle()
      let take = try #require(c.session.snapshot)
      c.script.replaceSource(NSAttributedString(string: "  \n"))
      #expect(c.session.pendingRevision && c.state.pending)
      #expect(!c.state.hasNotice)
      c.toggle()
      #expect(c.session.state == .paused)
      #expect(c.editor.currentTakeOffset == nil || c.editor.string == original)
      c.loadLatest()
      #expect(c.session.snapshot?.id == take.id)
      c.state.countdown = 0
      c.toggle()
      #expect(c.session.state == .running)
      #expect(c.session.snapshot?.attributed.string == original)
      c.stop()
      #expect(c.editor.string == "  \n")
    }
  }

  @Test func playAndPreviewOwnTransportFocusUntilStop() throws {
    let c = makeOperator()
    defer { c.close() }
    let window = try #require(c.window)
    window.makeFirstResponder(c.editor)
    let selection = NSRange(location: 2, length: 3)
    c.editor.setSelectedRange(selection)
    #expect(!OperatorWindow.acceptsTransport(window.firstResponder))
    c.execute(.toggle)
    #expect(window.firstResponder === c.preview)
    #expect(OperatorWindow.acceptsTransport(window.firstResponder))
    let space = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: " ",
        charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
    #expect(CommandRouter.route(space, window: window, controller: c))
    #expect(c.session.state == .paused)
    c.stop()
    #expect(window.firstResponder === c.editor)
    #expect(c.editor.selectedRange() == selection)
  }

  @Test func canceledDisplayChangeKeepsRunningOutput() throws {
    let c = makeOperator()
    defer { c.close() }
    let screen = try #require(c.window?.screen)
    let a = DisplayDescriptor(screen: screen, preference: .init(uuid: "a", name: "A"), id: 71)
    let b = DisplayDescriptor(screen: screen, preference: .init(uuid: "b", name: "B"), id: 72)
    c.displayProvider = { [a, b] }
    c.refreshScreens()
    c.presentOnDisplay(a.selectionKey) { _ in .alertFirstButtonReturn }
    let output = try #require(c.output)
    let driver = try #require(output.reflection.viewport.driver)
    c.toggle()
    let anchor = c.authoritative.captureAnchor()
    for key in [a.selectionKey, b.selectionKey, "gone"] {
      c.presentOnDisplay(key) { _ in .alertSecondButtonReturn }
      #expect(c.output === output)
      #expect(c.state.selectedDisplay == a.selectionKey)
      #expect(c.session.state == .running)
      #expect(c.authoritative.captureAnchor() == anchor)
      #expect(c.authoritative.driver === driver && driver.authoritative)
    }
  }
}

extension OperatorAuditTests {
  @Test func newScriptOnlyContainsTheFirstPaste() async throws {
    let doc = ScriptDocument()
    #expect(doc.source.length == 0)
    let c = OperatorWindowController(document: doc)
    defer { c.close() }
    let source = "My opening 🐚\n\nAnd the next line."
    #expect(c.authoritative.text.string.isEmpty)
    #expect(c.preview.showsEmptyState && c.authoritative.guide.isHidden && !c.focusButton.isEnabled)
    c.editor.insertText(source, replacementRange: c.editor.selectedRange())
    await settle(c)
    #expect(doc.source.string == source)
    #expect(c.authoritative.text.string == source)
    #expect(!c.preview.showsEmptyState && c.focusButton.isEnabled)
    #expect(!c.authoritative.guide.isHidden)
    c.editor.insertText("New", replacementRange: NSRange(location: 0, length: 2))
    c.toggle()
    #expect(c.session.snapshot?.attributed.string == doc.source.string)
    c.stop()
    c.editor.insertText("", replacementRange: NSRange(location: 0, length: doc.source.length))
    await settle(c)
    #expect(doc.source.length == 0)
    #expect(c.authoritative.text.string.isEmpty)
  }

  @Test func readyNavigationSurvivesFirstPlay() async throws {
    let c = makeOperator()
    defer { c.close() }
    await settle(c)
    c.execute(.nextParagraph)
    #expect(c.authoritative.currentPosition > 0)
    c.scrub(delta: 9, momentum: false)
    let start = c.authoritative.currentPosition
    c.execute(.reverse)
    c.toggle()
    await settle(c)
    #expect(c.session.timeline.direction == .reverse)
    #expect(abs(c.authoritative.currentPosition - start) < 1)
    #expect(c.session.state == .running)
  }

  @Test func leavingCountdownClearsPreviewBeforeNextFrame() throws {
    let c = makeOperator()
    defer { c.close() }
    c.state.countdown = 5
    c.toggle()
    c.authoritative.showCountdown(c.session.countdownDigit)
    let digit = c.authoritative.countdown
    let backdrop = try #require(digit.superview)
    #expect(!digit.isHidden && !backdrop.isHidden && backdrop.bounds.contains(digit.frame))
    #expect((backdrop.layer?.backgroundColor?.alpha ?? 0) > 0.9)
    #expect(c.playToolbarButton?.accessibilityLabel() == "Cancel Countdown")
    c.toggle()
    #expect(c.authoritative.countdown.isHidden && backdrop.isHidden)
    c.stop()
    #expect(c.authoritative.countdown.isHidden)
  }

  @Test func failedFirstTimerReturnsToEditing() async {
    for count in [8, 170] {
      let c = makeOperator(String(repeating: "Long line for a short recording\n", count: count))
      defer { c.close() }
      c.enableTimedScrolling(seconds: 1)
      await settle(c)
      #expect(c.session.state == .idle && c.editor.isEditable)
      #expect(c.session.timedDuration == nil && c.pendingTimedDuration == nil)
      #expect(c.state.status.contains("maximum"))
      #expect(c.state.status.contains("Choose ") && c.state.status.contains("seconds"))
      #expect(!c.state.status.contains("when ready"))
      #expect(PresentationCoordinator.shared.owner !== c)
    }
  }

  @Test func playbackBoundaryIgnoresTheDisplayedMessage() throws {
    let c = makeOperator()
    defer { c.close() }
    var style = c.state.style
    style.fontSize += 2
    c.changeStyle(style)
    #expect(!c.state.status.contains("Paused"))
    c.toggle()
    c.toggle()
    c.execute(.reverse)
    #expect(!c.session.message.contains("Timed Scrolling"))
    c.session.message = "Anfang"
    c.toggle()
    #expect(c.session.state == .running && c.session.timeline.direction == .forward)
    c.toggle()
    c.seek(try #require(c.session.timeline.upperBound))
    c.session.message = "Fin"
    c.toggle()
    #expect(c.session.state == .paused && c.authoritative.currentPosition == 0)
  }

  @Test func preparingAnotherScriptLeavesTheCurrentTakeAlone() async throws {
    let first = makeOperator()
    let second = makeOperator()
    defer {
      first.close()
      second.close()
    }
    first.toggle()
    second.toggle()
    #expect(first.session.state == .running)
    #expect(second.session.state == .idle)
    first.stop()
    second.enableTimedScrolling(seconds: 30)
    await settle(second)
    #expect(second.session.timedDuration == 30)
    #expect(PresentationCoordinator.shared.owner === second)
    first.toggle()
    #expect(first.session.state == .idle)
    #expect(PresentationCoordinator.shared.owner === second)
  }
}

extension OperatorAuditTests {
  @Test func findIsScopedToTheEditorAndMarkSurvivesReflow() async throws {
    let paragraphs = (1...105).map { "Paragraph \($0) 👩‍💻 of our recording." }
    let text = paragraphs.joined(separator: "\n\n")
    let c = makeOperator(text)
    defer { c.close() }
    let w = try #require(c.window)
    w.contentView?.layoutSubtreeIfNeeded()
    for _ in 0..<100 where c.state.measuringPreview { await settle(c) }
    #expect(!c.state.measuringPreview && c.state.wordCount == 630)
    #expect(c.editor.usesFindBar && c.editor.isIncrementalSearchingEnabled)
    let menu = NSMenuItem()
    menu.tag = Int(NSTextFinder.Action.showFindInterface.rawValue)
    c.findInScript(menu)
    let scroll = try #require(c.editor.enclosingScrollView)
    #expect(scroll.isFindBarVisible)
    let offset = (text as NSString).range(of: paragraphs[79]).location
    c.editor.setSelectedRange(NSRange(location: offset, length: 0))
    c.startHere()
    #expect(c.state.hasRehearsalMark)
    #expect(c.authoritative.currentPosition > 0)
    c.toggle()
    await settle(c)
    #expect(c.authoritative.captureAnchor()?.utf16Offset == offset)
    c.toggle()
    var style = c.state.style
    style.fontSize = 78
    c.changeStyle(style)
    await settle(c)
    c.seek(0)
    c.returnToMark()
    #expect(c.authoritative.captureAnchor()?.utf16Offset == offset)
    #expect(scroll.contentView.bounds.origin.y > 0)
    let position = c.authoritative.currentPosition
    NotificationCenter.default.post(
      name: NSScrollView.willStartLiveScrollNotification, object: scroll)
    c.editor.scrollToBeginningOfDocument(nil)
    #expect(c.state.browsingScript)
    c.returnToCurrentLine()
    #expect(!c.state.browsingScript && scroll.contentView.bounds.origin.y > 0)
    #expect(c.authoritative.currentPosition == position)
  }

  @Test func pendingTimersCanBeCanceledOrReplaced() async {
    let c = makeOperator(String(repeating: "A phrase to rehearse.\n", count: 135))
    defer { c.close() }
    c.enableTimedScrolling(seconds: 1)
    #expect(c.state.timerPending)
    c.turnOffTimedScrolling()
    await settle(c)
    #expect(c.session.state == .idle && c.editor.isEditable)
    c.enableTimedScrolling(seconds: 1)
    c.enableTimedScrolling(seconds: 300)
    await settle(c)
    #expect(c.state.timedDuration == 300 && c.state.timingError == nil)
    c.enableTimedScrolling(seconds: 1)
    #expect(c.state.timingError?.contains("Choose") == true && c.session.timedDuration == 300)
    c.turnOffTimedScrolling()
    #expect(c.session.timedDuration == nil)
    #expect(c.session.preferredLPM == c.script.model.preferredSpeedLinesPerMinute)
  }
}

extension OperatorAuditTests {
  @Test func stoppingDockAlwaysLeavesPausedPreviewAndAnInteractiveDock() async throws {
    let display = try #require(DisplayDescriptor.all().first)
    for source in ["preview", "floating", "output"] {
      for playing in [true, false] {
        let c = makeOperator(String(repeating: "A line to read.\n", count: 18))
        defer { c.close() }
        c.state.clickThrough = true
        c.selectDisplay(display.selectionKey)
        if source == "output" {
          c.showOutput(confirm: { _ in .alertFirstButtonReturn })
        } else if source == "floating" {
          c.showFloating()
        }
        c.authoritative.driver = nil
        if c.session.state == .idle || playing { c.toggle() }
        if !playing && c.session.state == .running { c.toggle() }
        await settle(c)
        c.seek(c.session.paragraphPositions[7])
        let anchor = try #require(c.authoritative.captureAnchor())
        let id = try #require(c.session.snapshot?.id)
        if source == "floating" {
          #expect(c.floating?.window?.ignoresMouseEvents == playing)
        }
        c.showCameraDock()
        let dock = try #require(c.cameraDock)
        dock.reflection.viewport.driver = nil
        await settle(c)
        c.toggle()
        #expect(c.session.state == .running)
        #expect(dock.window?.ignoresMouseEvents == false)
        if source == "preview" {
          c.execute(.exit)
        } else if source == "output" {
          let close = try #require(dock.root?.cameraDockControls?.closeButton)
          close.performClick(nil)
        } else {
          c.stopPresenting()
        }
        await settle(c)
        #expect(c.selectedPresentationSurface == "preview")
        #expect(c.session.state == .paused && !c.pendingResume && !c.pendingPlay)
        #expect(c.session.snapshot?.id == id)
        #expect(c.authoritative.captureAnchor()?.utf16Offset == anchor.utf16Offset)
        #expect(!c.editor.isEditable)
        c.stop()
      }
    }
  }
}

extension OperatorAuditTests {
  @Test func cancelingExplicitReturnLeavesDockIntact() async throws {
    let c = makeOperator()
    defer { c.close() }
    let display = try #require(DisplayDescriptor.all().first { $0.screen === c.window?.screen })
    c.selectDisplay(display.selectionKey)
    c.showOutput(confirm: { _ in .alertFirstButtonReturn })
    c.authoritative.driver = nil
    c.toggle()
    c.showCameraDock()
    let dock = try #require(c.cameraDock)
    dock.reflection.viewport.driver = nil
    await settle(c)
    var confirmations = 0
    c.confirmPresentation = { _ in
      confirmations += 1
      return .alertSecondButtonReturn
    }
    c.returnFromCameraDock()
    #expect(confirmations == 1 && c.cameraDock === dock)
    #expect(c.output == nil && c.session.state == .paused)
    #expect(c.returnFromDockTitle?.contains(display.preference.name) == true)
  }

  @Test func criticalInformationSurvivesIdleControlsAndStationaryPointer() throws {
    let c = makeOperator()
    defer { c.close() }
    // An opaque local preview must not inherit a transparent Floating preference.
    c.state.floatingOpacity = 0.3
    c.state.hideControls = true
    c.toggle()
    c.showControls()
    let w = try #require(c.window)
    let panel = try #require(c.panel?.window)
    c.lastPointer = NSEvent.mouseLocation
    c.lastPointerTime = -3
    c.progressTick()
    #expect(c.state.contrastWarning.isEmpty)
    #expect(c.state.secondaryControlsHidden)
    _ = w.makeFirstResponder(c.editor)
    #expect(!c.state.secondaryControlsHidden)
    c.focusPreview()
    c.lastPointerTime = -3
    c.progressTick()
    #expect(c.state.secondaryControlsHidden)
    #expect(w.toolbar?.isVisible == true)
    #expect(panel.alphaValue == 1)
    #expect(c.transportChrome.alphaValue == 1)
    c.state.hideControls = false
    #expect(!c.state.secondaryControlsHidden)
    c.progressTick()
    #expect(panel.alphaValue == 1 && w.toolbar?.isVisible == true)
    c.state.hideControls = true
    c.session.message = "Please check the script"
    c.refresh()
    c.lastPointerTime = -4
    c.progressTick()
    #expect(c.state.hasNotice && c.transportChrome.alphaValue == 1)
    #expect(!c.state.secondaryControlsHidden)
  }

  @Test func microphoneStatusIsExplicitBeforeAnyInstructions() {
    #expect(VoiceFollowUIState.commandPaused.microphoneLabel == "Mic on · Commands only")
    #expect(VoiceFollowUIState.suspended("Navigation").microphoneLabel == "Mic off")
    #expect(VoiceFollowUIState.listening.microphoneLabel == "Mic on · Listening")
    #expect(VoiceFollowUIState.holding("Awaiting speech").microphoneLabel == "Mic on · Holding")
    #expect(VoiceFollowUIState.ready.microphoneLabel == nil)
    #expect(VoiceFollowUIState.microphoneDenied.microphoneLabel == nil)
  }
}

extension OperatorAuditTests {
  private func key(
    _ window: NSWindow, _ code: UInt16, _ characters: String,
    _ modifiers: NSEvent.ModifierFlags = []
  ) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero,
        modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: code))
  }

  private func waitForDismissal(_ window: NSWindow) async {
    for _ in 0..<150 where window.attachedSheet != nil {
      try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(window.attachedSheet == nil)
  }

  @Test func recorderOnlyCommitsOnSaveAndRefreshesBothWindows() async throws {
    let c = makeOperator()
    let other = makeOperator()
    let previous = CommandRouter.map
    defer {
      c.close()
      other.close()
      CommandRouter.map = previous
    }
    let w = try #require(c.window)
    w.makeKeyAndOrderFront(nil)
    w.makeFirstResponder(c.editor)
    CommandRouter.map = CommandMap()
    c.recordShortcut(.toggle)
    var sheet = try #require(w.attachedSheet as? ShortcutSheet)
    #expect(sheet.recorder.accessibilityRole() == .button)
    #expect(sheet.recorder.accessibilityLabel()?.contains("Play / Pause") == true)
    #expect(!sheet.saveButton.isEnabled && sheet.cancelButton.isEnabled)
    #expect(sheet.firstResponder === sheet.recorder)
    sheet.recorder.keyDown(with: try key(sheet, 15, "r"))
    #expect(sheet.message.stringValue.contains("Reverse Direction") && !sheet.saveButton.isEnabled)
    sheet.recorder.keyDown(with: try key(sheet, 3, "f", .command))
    #expect(sheet.message.stringValue.contains("reserved") && !sheet.saveButton.isEnabled)
    sheet.recorder.keyDown(with: try key(sheet, 40, "k"))
    #expect(sheet.saveButton.isEnabled)
    #expect(CommandRouter.map.command(for: .init("k")) == nil)
    let escape = try key(sheet, 53, "\u{1b}")
    #expect(sheet.performKeyEquivalent(with: escape))
    await waitForDismissal(w)
    #expect(w.firstResponder === c.editor)
    #expect(CommandRouter.map.command(for: .init("k")) == nil)
    c.recordShortcut(.toggle)
    sheet = try #require(w.attachedSheet as? ShortcutSheet)
    let period = try key(sheet, 47, ".", .command)
    #expect(sheet.performKeyEquivalent(with: period))
    await waitForDismissal(w)
    #expect(CommandRouter.map.command(for: .init(".", command: true)) == nil)
    c.recordShortcut(.toggle)
    sheet = try #require(w.attachedSheet as? ShortcutSheet)
    sheet.mode.selectItem(withTitle: "Replace Space")
    sheet.recorder.keyDown(with: try key(sheet, 40, "k"))
    sheet.saveShortcut()
    await waitForDismissal(w)
    #expect(CommandRouter.map.command(for: .init("k")) == .toggle)
    #expect(CommandRouter.map.command(for: .init("space")) == nil)
    #expect(CommandRouter.map.command(for: .init("b")) == .toggle)
    #expect(TourStep.play.body.contains("K plays and pauses"))
    #expect(c.playToolbarButton?.toolTip?.contains("K") == true)
    #expect(other.playToolbarButton?.toolTip?.contains("K") == true)
    #expect(other.playToolbarButton?.toolTip?.contains("Space") == false)
    try CommandRouter.install(CommandMap())
    #expect(c.playToolbarButton?.toolTip?.contains("Space") == true)
  }

  @Test func tourKeyboardNavigationDoesNotConsumeTyping() throws {
    let c = makeOperator()
    defer { c.close() }
    let w = try #require(c.window)
    w.makeKeyAndOrderFront(nil)
    w.makeFirstResponder(c.editor)
    c.welcomeTourAction()
    #expect(c.tour.currentStep == .script)
    let forward = try key(w, 30, "]", .command)
    let back = try key(w, 33, "[", .command)
    let letter = try key(w, 40, "k")
    let escape = try key(w, 53, "\u{1b}")
    #expect(!c.handleTourKey(letter))
    #expect(c.handleTourKey(forward))
    #expect(c.tour.currentStep == .pace)
    #expect(c.handleTourKey(back))
    #expect(c.tour.currentStep == .script)
    #expect(c.handleTourKey(escape))
    #expect(!c.tour.isActive && w.firstResponder === c.editor)
  }
}

extension OperatorAuditTests {
  @Test func mainMenuTracksWindowStateWithoutRetargetingItems() async throws {
    let oldMenu = NSApp.mainMenu
    let oldHelp = NSApp.helpMenu
    let oldWindows = NSApp.windowsMenu
    let a = makeOperator()
    let b = makeOperator("")
    let app = AppDelegate()
    let prefs = OperatorPreferences.shared
    let oldStep = prefs.fineStep
    defer {
      prefs.fineStep = oldStep
      app.settings?.close()
      b.close()
      a.close()
      NSApp.mainMenu = oldMenu
      NSApp.helpMenu = oldHelp
      NSApp.windowsMenu = oldWindows
    }
    app.buildMenu(containerIdentifier: "")
    let menu = try #require(NSApp.mainMenu)
    let w = try #require(a.window)
    let view = try #require(menu.item(withTitle: "View")?.submenu)
    let playback = try #require(menu.item(withTitle: "Playback")?.submenu)
    let present = try #require(menu.item(withTitle: "Present")?.submenu)
    let file = try #require(menu.item(withTitle: "File")?.submenu)
    // A background xctest host may never become the active application.
    func focus(_ window: NSWindow?) {
      app.keyWindow = { [weak window] in window }
      app.menuNeedsUpdate(present)
    }
    await settle(a)
    focus(w)
    playback.update()
    view.update()
    file.update()
    present.update()
    #expect(!file.items.contains { $0.title.contains("iCloud") })
    #expect(present.item(withTitle: "On Display")?.submenu?.items.isEmpty == false)
    #expect(present.item(withTitle: "Camera Dock")?.isEnabled == true)
    #expect(present.item(withTitle: "Stop Presenting")?.isEnabled == false)
    #expect(playback.item(withTitle: "Stop Take")?.isEnabled == false)
    #expect(view.item(withTitle: a.isInspectorVisible ? "Hide Inspector" : "Show Inspector") != nil)
    b.state.inspectorTab = "text"
    a.state.inspectorTab = "output"
    #expect(b.state.inspectorTab == "text")
    prefs.fineStep = 5
    #expect(a.state.fineStep == 5 && b.state.fineStep == 5)
    let speed = a.state.speed
    app.faster()
    #expect(a.state.speed == speed + 5)
    a.execute(.slower)
    #expect(a.state.speed == speed)
    a.showFloating()
    a.authoritative.driver = nil
    await settle(a)
    focus(try #require(a.panel?.window))
    #expect(app.current === a)
    present.update()
    playback.update()
    #expect(present.item(withTitle: "Stop Presenting")?.isEnabled == true)
    #expect(present.item(withTitle: "Floating Window")?.state == .on)
    #expect(playback.item(withTitle: "Stop Take")?.isEnabled == true)
    await settle(b)
    focus(b.window)
    #expect(app.current === b)
    present.update()
    playback.update()
    #expect(playback.item(withTitle: "Play")?.isEnabled == false)
    #expect(present.item(withTitle: "Camera Dock")?.isEnabled == false)
    #expect(present.item(withTitle: "Stop Presenting")?.isEnabled == false)
    #expect(a.floating != nil)
    app.showSettings()
    focus(try #require(app.settings?.window))
    #expect(app.settings?.window?.isVisible == true && app.current == nil)
  }
}

extension OperatorAuditTests {
  @Test func highContrastKeepsScriptColorsAndRunningGeometry() async throws {
    let c = makeOperator()
    defer { c.close() }
    let doc = c.script
    let sourced = NSMutableAttributedString(
      string: doc.source.string,
      attributes: [.font: NSFont.boldSystemFont(ofSize: 18), .foregroundColor: NSColor.black])
    let middle = NSRange(location: 13, length: 6)
    sourced.addAttributes(
      [.foregroundColor: NSColor.white, .backgroundColor: NSColor.white], range: middle)
    doc.replaceSource(sourced)
    var style = c.state.style
    style.mode = .preserveSource
    c.changeStyle(style)
    await settle(c)
    c.toggle()
    await settle(c)
    let viewport = c.authoritative
    let takeID = c.session.snapshot?.id
    let position = viewport.currentPosition
    let layout = viewport.layoutCount
    let saved = try doc.data(ofType: ScriptDocument.nativeType)
    let prompt = viewport.text.attributedString().copy() as! NSAttributedString
    #expect(!c.state.contrastWarning.isEmpty)
    c.toggleHighContrast()
    #expect(c.state.highContrastText && c.state.contrastWarning.isEmpty)
    #expect(viewport.contrastInk == .white)
    #expect(c.session.state == .running && viewport.layoutCount == layout)
    #expect(viewport.currentPosition == position)
    #expect(c.session.snapshot?.id == takeID)
    let visible = viewport.text.attributedString()
    #expect(visible.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .white)
    #expect(visible.attribute(.backgroundColor, at: middle.location, effectiveRange: nil) == nil)
    #expect(
      visible.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        == prompt.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
    #expect(visible.string == prompt.string)
    #expect(doc.source == sourced && c.session.snapshot?.attributed == sourced)
    #expect(try doc.data(ofType: ScriptDocument.nativeType) == saved)
    c.showFloating()
    await settle(c)
    #expect(c.authoritative.contrastInk == .white)
    c.state.floatingOpacity = 0.3
    c.updateFloatingOptions()
    #expect(!c.state.contrastWarning.isEmpty)
    #expect(c.floating?.window?.alphaValue == 0.3)
    c.state.floatingOpacity = 1
    c.updateFloatingOptions()
    #expect(c.state.contrastWarning.isEmpty)
    style.backgroundRGBA = [0.98, 0.98, 0.98, 1]
    c.changeStyle(style)
    #expect(c.authoritative.contrastInk == .black)
    #expect(viewport.contrastInk == .black)
    #expect(c.state.contrastWarning.isEmpty)
    c.toggleHighContrast()
    #expect(viewport.contrastInk == nil && c.authoritative.contrastInk == nil)
    #expect(viewport.text.attributedString() == prompt)
    #expect(!c.state.contrastWarning.isEmpty)
    #expect(c.session.snapshot?.id == takeID && doc.source == sourced)
    #expect(
      viewport.text.attributedString().attribute(
        .backgroundColor, at: middle.location, effectiveRange: nil) as? NSColor == .white)
  }
}

extension OperatorAuditTests {
  @Test func progressAndRemainingUseTheSameTake() async throws {
    let c = makeOperator(String(repeating: "One two three four five six seven eight\n", count: 10))
    defer { c.close() }
    await settle(c)
    c.enableTimedScrolling(seconds: 60)
    await settle(c)
    #expect(c.session.timedDuration == 60)
    #expect(c.readout.remaining == "1:00")
    #expect(c.readout.status == "Paused · Timed" && !c.state.hasNotice)
    c.toggle()
    #expect(c.readout.status == "Playing · Timed" && c.state.timedDuration == 60)
    c.toggle()
    #expect(c.readout.pace.contains("lines/min"))
    #expect(c.readout.values.estimatedWPM != nil)
    let end = try #require(c.session.timeline.upperBound)
    try c.session.seek(end / 2)
    c.progressTick()
    #expect(abs(c.readout.values.progress - 0.5) < 0.001)
    c.updateReadout()
    #expect(abs(c.readout.values.progress - 0.5) < 0.001)
    c.stop()
    c.restart()
    #expect(c.session.state == .idle && c.readout.status == "Ready")
    #expect(c.session.notice == nil)
    #expect(TakeReadout.stamp(3_665) == "1:01:05")
    #expect(TakeReadout.stamp(.infinity) == "0:00")
    #expect(TakeReadout.spoken(30) != TakeReadout.spoken(nil))
    #expect(TakeReadout.stepLabel(-10) == "Decrease speed by 10 lines per minute")
    #expect(TakeReadout.stepLabel(1) == "Increase speed by 1 line per minute")
  }

  @Test func changesAnnounceOnceWithoutReadingEveryFrame() {
    let ready = OperatorTransition()
    let countdown = OperatorTransition(playback: .countingDown, action: .cancelCountdown)
    let playing = OperatorTransition(playback: .running, action: .pause)
    let paused = OperatorTransition(playback: .paused, action: .resume)
    #expect(countdown.announcement(after: ready)?.contains("Cancel Countdown") == true)
    #expect(countdown.announcement(after: countdown) == nil)
    #expect(paused.announcement(after: countdown)?.contains("Countdown canceled") == true)
    #expect(playing.announcement(after: countdown)?.contains("Playing") == true)
    #expect(playing.announcement(after: playing) == nil)
    #expect(paused.announcement(after: playing)?.contains("Resume") == true)
    var listening = paused
    listening.voice = .commandPaused
    #expect(listening.announcement(after: paused)?.contains("Commands only") == true)
    var suspended = paused
    suspended.voice = .suspended("Manual")
    #expect(suspended.announcement(after: listening)?.contains("Mic off") == true)
    #expect(paused.announcement(after: suspended) == nil)
    #expect(ready.announcement(after: paused)?.contains("Editing available") == true)
  }

  @Test func controlsPanelConnectsTheKeyboardLoopAfterLayout() async throws {
    let c = makeOperator()
    defer { c.close() }
    let w = try #require(c.window)
    w.makeKeyAndOrderFront(nil)
    await settle(c)
    c.showControls()
    let panel = try #require(c.panel)
    let window = try #require(panel.window)
    window.makeKeyAndOrderFront(nil)
    await settle(c)
    #expect(panel.transportButtons.allSatisfy { !$0.refusesFirstResponder })
    #expect(c.playToolbarButton?.refusesFirstResponder == false)
    #expect(c.playToolbarButton?.accessibilityRole() == .button)
    #expect(window.makeFirstResponder(window.contentView))
    if NSApp.isFullKeyboardAccessEnabled {
      var visited = Set<PlaybackCommand>()
      for _ in 0..<18 {
        window.selectNextKeyView(nil)
        if let action = window.firstResponder as? ActionButton, let command = action.playbackCommand
        {
          visited.insert(command)
        }
      }
      #expect(visited == Set(PlaybackCommand.transportButtons))
      #expect(w.makeFirstResponder(c.playToolbarButton))
    }
  }
}

extension OperatorAuditTests {
  @Test func focusAndCompactInspectorPreserveTakeAndWindow() async throws {
    let c = makeOperator(String(repeating: "Read to the guide.\n", count: 50))
    defer { c.close() }
    let window = try #require(c.window)
    window.makeKeyAndOrderFront(nil)
    c.toggle()
    await settle(c)
    try c.session.seek(350)
    c.applyCurrentPosition()
    let id = c.session.snapshot?.id
    let logical = c.session.logicalSize
    let anchor = try #require(c.authoritative.captureAnchor())
    let position = c.authoritative.currentPosition
    let count = c.authoritative.layoutCount
    let layoutSize = c.authoritative.text.textContainer?.size
    let originalFrame = window.frame
    let originalPreview = c.preview.frame.width
    let inspectorWasVisible = c.isInspectorVisible
    c.toggleFocusMode()
    await settle(c)
    #expect(c.isFocusMode && !c.isInspectorVisible)
    #expect(c.splitController.splitViewItems.first?.isCollapsed == true)
    #expect(c.preview.frame.width > originalPreview)
    #expect(window.frame == originalFrame)
    #expect(window.firstResponder === c.preview)
    #expect(window.performKeyEquivalent(with: try key(window, 53, "\u{1b}")))
    #expect(!c.isFocusMode && c.isInspectorVisible == inspectorWasVisible)
    #expect(window.frame == originalFrame)
    for size in [CGSize(width: 1002, height: 800), CGSize(width: 980, height: 640)] {
      // AppKit can cap the requested height on a short display before the inspector opens.
      let requested = CGRect(origin: originalFrame.origin, size: size)
      let fitted = window.constrainFrameRect(requested, to: window.screen)
      window.setFrame(requested, display: false)
      let resizedFrame = window.frame
      #expect(resizedFrame.size == fitted.size)
      c.balancePanes()
      #expect(!c.isInspectorVisible && c.preview.frame.width >= 540)
      #expect(c.authoritative.text.textContainer?.size == layoutSize)
      #expect(c.authoritative.captureAnchor() == anchor)
      #expect(c.previewCaption.stringValue.hasPrefix("Local Preview · Unmirrored"))
      #expect(!c.transportChrome.frame.intersects(c.previewCaption.frame))
      #expect(c.preview.frame.minY - c.transportChrome.frame.maxY < 60)
      c.toggleInspector()
      #expect(c.inspectorPopover?.isShown == true)
      #expect(window.frame == resizedFrame)
      c.toggleInspector()
      #expect(window.frame == resizedFrame)
      #expect(c.inspectorItem?.isCollapsed == true)
      #expect(
        abs(c.preview.frame.height - c.preview.frame.width * logical.height / logical.width) < 1)
    }
    #expect(c.session.snapshot?.id == id && c.session.state == .running)
    #expect(c.authoritative.captureAnchor() == anchor)
    #expect(c.authoritative.currentPosition == position)
    #expect(c.authoritative.layoutCount == count)
    #expect(c.session.logicalSize == logical)
    #expect(c.focusStopButton.isHidden)
    c.toggleFocusMode()
    #expect(!c.focusStopButton.isHidden)
    c.focusStopButton.performClick(nil)
    #expect(!c.isFocusMode && c.editor.isEditable && window.firstResponder === c.editor)
  }

  @Test func longDisplayNamesFollowMirrorState() {
    let name = String(repeating: "Conference Room ", count: 12)
    let caption = OperatorWindowController.previewCaption(
      screen: name, size: CGSize(width: 1920, height: 1080), mirrored: true)
    #expect(caption.hasPrefix("Preview · Mirrored · " + name))
    #expect(caption.hasSuffix("1920 × 1080"))
  }
}

extension OperatorAuditTests {
  @Test func floatingControlsAvoidTitleAndReadingLineAtMinimumSize() async throws {
    let c = makeOperator(String(repeating: "Good morning. Today we start here.\n", count: 75))
    defer { c.close() }
    c.state.clickThrough = false
    c.showFloating()
    let root = try #require(c.floating?.root)
    let panel = try #require(c.floating?.window)
    c.authoritative.driver = nil
    await settle(c)
    let close = try #require(panel.standardWindowButton(.closeButton))
    #expect(close.isEnabled && !close.isHidden)
    #expect(panel.isMovableByWindowBackground)
    #expect(c.state.action == .play)
    let hostingView = try #require(root.grip.subviews.first)
    #expect(!OperatorWindow.acceptsTransport(hostingView))
    for size in [CGSize(width: 320, height: 180), CGSize(width: 960, height: 420)] {
      panel.setFrame(CGRect(origin: panel.frame.origin, size: size), display: false)
      c.floatingResized()
      await settle(c)
      for reflected in [false, true] {
        c.state.vertical = reflected
        c.reflect()
        root.layoutSubtreeIfNeeded()
        let grip = root.grip.frame
        let guide = c.state.style.readingGuideFraction
        let y = root.bounds.height * (reflected ? guide : 1 - guide)
        #expect(root.bounds.contains(grip))
        #expect(grip.width <= 400 && grip.maxY <= panel.contentLayoutRect.maxY)
        #expect(reflected ? y > grip.maxY : y < grip.minY)
        #expect(root.grip.alphaValue == 1)
      }
    }
    c.toggle()
    await settle(c)
    #expect(c.state.action == .pause)
    let id = c.session.snapshot?.id
    close.performClick(nil)
    await settle(c)
    #expect(c.floating == nil && c.session.state == .paused)
    #expect(c.session.snapshot?.id == id && !c.pendingResume && !c.pendingPlay)
  }
}

extension OperatorAuditTests {
  @Test func settledPreviewCanStartAndStopWithoutChangingTheReadingLayout() async throws {
    let text = String(repeating: "These are the words of the first draft.\n", count: 201)
    let c = makeOperator(text)
    defer { c.close() }
    let viewport = c.authoritative
    for _ in 0..<200 where c.state.measuringPreview { await settle(c) }
    let bounds = try #require(c.session.timeline.upperBound)
    let paragraphs = c.session.paragraphPositions
    let count = viewport.layoutCount
    c.scrub(delta: 142, momentum: false)
    let initial = try #require(viewport.captureAnchor())
    let position = viewport.currentPosition
    #expect(position > 0)
    c.toggle()
    let take = try #require(c.session.snapshot)
    #expect(c.session.state == .running && !c.session.measuring)
    #expect(c.session.timeline.upperBound == bounds && c.session.paragraphPositions == paragraphs)
    #expect(viewport.currentPosition == position && viewport.layoutCount == count)
    #expect(viewport.captureAnchor()?.snapshotID == take.id && take.id != initial.snapshotID)
    #expect(viewport.captureAnchor()?.utf16Offset == initial.utf16Offset)
    #expect(viewport.restore(initial) == nil && viewport.voiceLineTable != nil)
    c.stop()
    #expect(viewport.layoutCount == count && viewport.currentPosition == 0)
    #expect(viewport.captureAnchor()?.snapshotID != take.id)
    #expect(c.session.words == 201 * 8 && !c.state.measuringPreview)
    c.script.replaceSource(NSAttributedString(string: "New opening.\n" + text))
    c.toggle()
    await settle(c)
    #expect(viewport.layoutCount > count)
    #expect(viewport.text.string.hasPrefix("New opening.") && c.session.words == 201 * 8 + 2)
  }

  @Test func editsWithEquivalentUnicodeStillMoveParagraphOffsets() {
    let c = makeOperator("Café\nRead here.")
    defer { c.close() }
    let v = c.authoritative
    #expect(v.metrics.paragraphStarts == [0, 5])
    c.script.replaceSource(NSAttributedString(string: "Cafe\u{301}\nRead here."))
    c.render()
    #expect(v.metrics.paragraphStarts == [0, 6])
  }
}

extension OperatorAuditTests {
  @Test func playingDuringALongEditUsesTheLatestWords() async throws {
    let c = makeOperator()
    defer { c.close() }
    let latest = String(repeating: "Read the latest revision here.\n", count: 1800)
    c.editor.selectAll(nil)
    c.editor.insertText(latest, replacementRange: c.editor.selectedRange())
    c.editor.insertText("Finish.", replacementRange: c.editor.selectedRange())
    #expect(c.state.measuringPreview)
    c.toggle()
    let id = try #require(c.session.snapshot?.id)
    let count = c.authoritative.layoutCount
    await settle(c)
    #expect(c.session.snapshot?.attributed.string == latest + "Finish.")
    #expect(c.session.state == .running && c.session.words == 9001)
    #expect(c.authoritative.text.string == latest + "Finish.")
    #expect(!c.state.measuringPreview && !c.session.measuring)
    #expect(c.session.snapshot?.id == id && c.authoritative.layoutCount == count)
  }
}
