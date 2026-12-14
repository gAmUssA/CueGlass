import AppKit
import CueFlowCore

extension PlaybackCommand {
  /// Names shown in the shortcut picker and the recorder panel. Raw values stay the stored contract.
  var title: String {
    switch self {
    case .toggle: "Play / Pause"
    case .faster: "Faster"
    case .slower: "Slower"
    case .jumpFaster: "Faster (large step)"
    case .jumpSlower: "Slower (large step)"
    case .nextParagraph: "Next Paragraph"
    case .previousParagraph: "Previous Paragraph"
    case .restart: "Restart"
    case .reverse: "Reverse Direction"
    case .exit: "Stop Presenting"
    case .cameraDock: "Camera Dock"
    }
  }
}

@MainActor final class ShortcutRecorder: NSView {
  var capture: ((KeyChord) -> Void)?
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) { capture?(CommandRouter.chord(event)) }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    capture?(CommandRouter.chord(event))
    return true
  }
  override func draw(_ dirtyRect: NSRect) {
    "Press the new key combination".draw(
      at: NSPoint(x: 24, y: 40),
      withAttributes: [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.labelColor])
  }
}
extension OperatorWindowController {
  func otherFonts() {
    guard let window, state.style.mode == .normalized else { return }
    // A document sheet keeps the shared Fonts panel free for editor formatting.
    let chooser = NSAlert()
    chooser.messageText = "Choose a prompt font"
    chooser.informativeText =
      "This changes the prompt for this script. The editor keeps its formatting."
    let families = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 290, height: 26))
    families.setAccessibilityLabel("Prompt font family")
    families.addItems(withTitles: ["System", "System Serif"])
    families.menu?.addItem(.separator())
    families.addItems(
      withTitles: NSFontManager.shared.availableFontFamilies.filter {
        !$0.hasPrefix(".")
      }.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    if state.style.fontIdentifier != nil,
      let name = PresentationFont.resolve(state.style).familyName
    {
      families.selectItem(withTitle: name)
    } else {
      families.selectItem(at: state.style.systemDesign == .serif ? 1 : 0)
    }
    chooser.accessoryView = families
    chooser.addButton(withTitle: "Use Font")
    chooser.addButton(withTitle: "Cancel")
    chooser.beginSheetModal(for: window) { [weak self] response in
      guard response == .alertFirstButtonReturn, let self,
        self.state.style.mode == .normalized
      else { return }
      var style = self.state.style
      style.systemDesign = families.indexOfSelectedItem == 1 ? .serif : .default
      if families.indexOfSelectedItem < 2 {
        style.fontIdentifier = nil
      } else if let family = families.titleOfSelectedItem,
        let font = NSFontManager.shared.font(
          withFamily: family, traits: [], weight: 5, size: style.fontSize),
        !font.fontName.hasPrefix(".")
      {
        style.fontIdentifier = font.fontName
      } else {
        self.state.status = "Choose another font. This family is unavailable."
        return
      }
      if style != self.state.style { self.changeStyle(style) }
    }
  }
  func recordShortcut(_ command: PlaybackCommand) {
    let panel = NSPanel(
      contentRect: CGRect(x: 0, y: 0, width: 340, height: 100), styleMask: [.titled, .closable],
      backing: .buffered, defer: false)
    panel.title = "Shortcut · \(command.title)"
    panel.isReleasedWhenClosed = false
    let recorder = ShortcutRecorder(frame: panel.contentView?.bounds ?? .zero)
    panel.contentView = recorder
    recorder.capture = { [weak self, weak panel] chord in
      guard let self else { return }
      do {
        try CommandRouter.map.bind(chord, to: command)
        try CommandRouter.save()
        if let panel {
          self.window?.endSheet(panel)
          panel.close()
        }
        self.refresh()
        self.state.status = "Shortcut saved: \(chord.label)"
      } catch let error as NSError {
        self.state.status =
          "Shortcut conflicts with another command or a reserved Mac shortcut (\(error.code)). Choose another key."
      }
    }
    if let window { window.beginSheet(panel) } else { panel.makeKeyAndOrderFront(nil) }
    panel.makeFirstResponder(recorder)
  }
  func saveOperatorPreferences() {
    guard ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" else { return }
    UserDefaults.standard.set(state.fineStep, forKey: "fineStep")
    UserDefaults.standard.set(state.jumpStep, forKey: "jumpStep")
    UserDefaults.standard.set(state.maximum, forKey: "maximumLPM")
    UserDefaults.standard.set(state.countdown, forKey: "countdown")
    UserDefaults.standard.set(state.hideControls, forKey: "hideControls")
    UserDefaults.standard.set(state.floatingOpacity, forKey: "floatingOpacity")
    UserDefaults.standard.set(state.clickThrough, forKey: "clickThrough")
    UserDefaults.standard.set(state.overFullScreen, forKey: "overFullScreen")
  }
}
