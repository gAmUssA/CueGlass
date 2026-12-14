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
    doc.source = NSAttributedString(string: text)
    let c = OperatorWindowController(
      document: doc,
      voiceCapabilityOverride: .init(majorVersion: 14, speechTranscriberAvailable: false))
    doc.addWindowController(c)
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
      #expect(c.session.pendingRevision)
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
