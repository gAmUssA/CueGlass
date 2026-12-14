import AppKit
import CueFlowCore

extension PlaybackCommand {
  static let transportButtons: [Self] = [
    .restart, .previousParagraph, .toggle, .nextParagraph, .reverse,
  ]
  var symbol: String {
    switch self {
    case .restart: "backward.end.fill"
    case .previousParagraph: "chevron.up"
    case .nextParagraph: "chevron.down"
    case .reverse: "arrow.up.arrow.down"
    case .toggle: "play.fill"
    case .faster: "plus"
    case .slower: "minus"
    case .jumpFaster: "forward.fill"
    case .jumpSlower: "backward.fill"
    case .cameraDock: "macbook"
    case .exit: "xmark"
    }
  }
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

@MainActor enum OperatorAnnouncement {
  static func post(_ text: String, in window: NSWindow?) {
    guard let window, window.isKeyWindow, NSWorkspace.shared.isVoiceOverEnabled else { return }
    NSAccessibility.post(
      element: window, notification: .announcementRequested,
      userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
  }
}

/// A native, focusable button handles one candidate at a time. Tab and Return keep
/// their normal sheet meanings. Escape and Command-period cancel even after capture.
@MainActor final class ShortcutRecorder: NSButton {
  var capture: ((KeyChord) -> Void)?
  var cancel: (() -> Void)?
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) {
    if !record(event) { super.keyDown(with: event) }
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if window?.firstResponder === self, record(event) { return true }
    return super.performKeyEquivalent(with: event)
  }
  @discardableResult func record(_ event: NSEvent) -> Bool {
    let chord = CommandRouter.chord(event)
    if chord.key == "escape" || chord == KeyChord(".", command: true) {
      cancel?()
      return true
    }
    guard ![36, 48, 76].contains(event.keyCode) else { return false }
    if !event.isARepeat { capture?(chord) }
    return true
  }
}

@MainActor final class ShortcutSheet: NSPanel {
  let recorder = ShortcutRecorder(frame: .zero)
  let mode = NSPopUpButton(frame: .zero)
  let message = NSTextField(wrappingLabelWithString: "")
  let saveButton = NSButton(title: "Save", target: nil, action: nil)
  let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
  private let commands = NSPopUpButton(frame: .zero)
  private let current = NSTextField(wrappingLabelWithString: "")
  private var aliases: [KeyChord] = []
  private var command: PlaybackCommand
  private var candidate: KeyChord?
  private var replacement: KeyChord? {
    let i = mode.indexOfSelectedItem - 1
    return aliases.indices.contains(i) ? aliases[i] : nil
  }

  init(command: PlaybackCommand) {
    self.command = command
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 440, height: 284),
      styleMask: [.titled], backing: .buffered, defer: false)
    title = "Record Shortcut"
    isReleasedWhenClosed = false
    let heading = NSTextField(labelWithString: "Record Shortcut")
    heading.font = .preferredFont(forTextStyle: .headline)
    commands.addItems(withTitles: PlaybackCommand.allCases.map(\.title))
    commands.selectItem(withTitle: command.title)
    commands.target = self
    commands.action = #selector(changeCommand)
    commands.setAccessibilityLabel("Playback command")
    mode.target = self
    mode.action = #selector(startRecording)
    mode.setAccessibilityLabel("Add or replace a shortcut")
    let row = NSStackView(views: [commands, mode])
    row.distribution = .fillEqually
    current.textColor = .secondaryLabelColor
    current.maximumNumberOfLines = 2
    current.lineBreakMode = .byTruncatingTail
    message.font = .systemFont(ofSize: 13)
    recorder.setButtonType(.momentaryPushIn)
    recorder.setAccessibilityElement(true)
    recorder.setAccessibilityRole(.button)
    recorder.bezelStyle = .rounded
    recorder.controlSize = .large
    recorder.target = self
    recorder.action = #selector(startRecording)
    recorder.capture = { [weak self] in self?.capture($0) }
    recorder.cancel = { [weak self] in self?.cancelOperation(nil) }
    recorder.setAccessibilityHelp("Press one shortcut. Tab moves to the buttons. Escape cancels.")
    recorder.refusesFirstResponder = false
    cancelButton.target = self
    cancelButton.action = #selector(cancelOperation(_:))
    cancelButton.keyEquivalent = "\u{1b}"
    saveButton.target = self
    saveButton.action = #selector(saveShortcut)
    saveButton.keyEquivalent = "\r"
    let buttons = NSStackView(views: [NSView(), cancelButton, saveButton])
    let stack = NSStackView(views: [heading, row, current, recorder, message, NSView(), buttons])
    stack.orientation = .vertical
    stack.alignment = .leading
    for view in [row, current, recorder, message, buttons] {
      view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    guard let contentView else { return }
    contentView.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
      stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
      stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
      stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
      saveButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 82),
      cancelButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 82),
    ])
    initialFirstResponder = recorder
    changeCommand()
  }
  required init?(coder: NSCoder) { fatalError("Use init(command:)") }

  @objc private func changeCommand() {
    command = PlaybackCommand.allCases[commands.indexOfSelectedItem]
    let all = CommandRouter.map.shortcuts(for: command)
    aliases = all.filter { $0 != .escape }
    mode.removeAllItems()
    mode.addItem(withTitle: "Add Shortcut")
    mode.addItems(withTitles: aliases.map { "Replace \($0.label)" })
    current.stringValue =
      all.isEmpty
      ? "No shortcuts assigned"
      : "Current shortcuts  " + all.map(\.label).joined(separator: "  ·  ")
    current.toolTip = current.stringValue
    recorder.setAccessibilityLabel("Record a shortcut for \(command.title)")
    startRecording()
  }

  @objc private func startRecording() {
    candidate = nil
    saveButton.isEnabled = false
    recorder.title = "Press a shortcut"
    message.stringValue = "Clicker keys work when the preview has focus. Escape cancels."
    message.textColor = .secondaryLabelColor
    makeFirstResponder(recorder)
  }

  private func capture(_ chord: KeyChord) {
    candidate = nil
    saveButton.isEnabled = false
    recorder.title = chord.label
    message.textColor = .labelColor
    do throws(BindingError) {
      var next = CommandRouter.map
      try next.bind(chord, to: command, replacing: replacement)
      candidate = chord
      saveButton.isEnabled = true
      message.stringValue =
        replacement.map {
          "Save to replace \($0.label) with \(chord.label). Other shortcuts stay the same."
        } ?? "Save to add \(chord.label) and keep all current shortcuts."
    } catch let error {
      switch error {
      case .conflict:
        let name = CommandRouter.map.command(for: chord)?.title ?? "another command"
        message.stringValue =
          "\(chord.label) is already assigned to \(name). Choose another shortcut."
      case .reserved:
        message.stringValue =
          "\(chord.label) is reserved by macOS or CueGlass. Choose another shortcut."
      case .invalid:
        recorder.title = "Press a shortcut"
        message.stringValue = "Choose a letter, a number, an arrow or a clicker key."
      }
    }
    recorder.setAccessibilityValue(recorder.title)
    OperatorAnnouncement.post(message.stringValue, in: self)
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let key = CommandRouter.chord(event)
    if key.key == "escape" || key == KeyChord(".", command: true) {
      cancelOperation(nil)
      return true
    }
    if firstResponder === recorder, recorder.record(event) { return true }
    return super.performKeyEquivalent(with: event)
  }

  override func cancelOperation(_ sender: Any?) { sheetParent?.endSheet(self, returnCode: .cancel) }

  @objc func saveShortcut() {
    guard let candidate else { return }
    do {
      var next = CommandRouter.map
      try next.bind(candidate, to: command, replacing: replacement)
      try CommandRouter.install(next)
      sheetParent?.endSheet(self, returnCode: .OK)
    } catch is BindingError {
      changeCommand()
      message.stringValue = "Shortcuts changed in another window. Record your shortcut again."
      OperatorAnnouncement.post(message.stringValue, in: self)
    } catch let error as NSError {
      message.stringValue = "Couldn’t save shortcuts. " + error.localizedDescription
      OperatorAnnouncement.post(message.stringValue, in: self)
    }
  }

  static func show(for command: PlaybackCommand, in window: NSWindow) {
    guard window.attachedSheet == nil else { return }
    let sheet = ShortcutSheet(command: command)
    let previous = window.firstResponder
    window.beginSheet(sheet) { [weak window, weak previous] _ in
      guard let window, let previous,
        previous === window || (previous as? NSView)?.window === window
      else { return }
      window.makeFirstResponder(previous)
    }
    sheet.makeFirstResponder(sheet.recorder)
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
    if let window { ShortcutSheet.show(for: command, in: window) }
  }
}
