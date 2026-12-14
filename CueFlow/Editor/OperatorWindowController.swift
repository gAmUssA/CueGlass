import AppKit
import CueFlowCore
import QuartzCore
import Speech
import SwiftUI

struct VoiceFollowPlatformCapability: Equatable {
  let majorVersion: Int
  let speechTranscriberAvailable: Bool

  var allowsVoiceFollow: Bool { majorVersion >= 26 && speechTranscriberAvailable }
}

@MainActor final class OperatorState: ObservableObject {
  @Published var status = "Ready" { didSet { hasNotice = true } }
  @Published var hasNotice = false
  @Published var blockedByOtherScript = false
  @Published var action: TransportAction = .play
  @Published var timingError: String?
  @Published var durationHint: String?
  @Published var timedDuration: Double?
  @Published var timerPending = false
  @Published var cloud = "iCloud not configured in this build"
  @Published var speed = 30.0
  @Published var maximum = 240.0
  @Published var fineStep = 1.0
  @Published var jumpStep = 10.0
  @Published var countdown = 0
  @Published var duration = 300.0
  @Published var hideControls = false {
    didSet { if !hideControls { onShowControls?() } }
  }
  @Published var secondaryControlsHidden = false
  var onShowControls: (() -> Void)?
  @Published var floatingOpacity = 0.85
  var floatingPercent: String {
    floatingOpacity.formatted(.percent.precision(.fractionLength(0)))
  }
  @Published var clickThrough = false
  @Published var overFullScreen = true
  @Published var contrastWarning = ""
  @Published var highContrastText = false
  var contrastAction: String {
    highContrastText ? "Restore Colors" : "Use High-Contrast Text"
  }
  @Published var style = ReadingStyle()
  @Published var horizontal = UserDefaults.standard.bool(forKey: "reflectHorizontal")
  @Published var vertical = UserDefaults.standard.bool(forKey: "reflectVertical")
  @Published var calibrated = false
  @Published var calibrating = false
  @Published var selectedDisplay = ""
  @Published var displays: [String] = []
  @Published var inspectorTab = UserDefaults.standard.string(forKey: "inspectorTab") ?? "text"
  @Published var liveDestination: String?
  @Published var empty = true
  @Published var canInsertSample = true
  @Published var dropFailures: [String] = []
  var dropSummary: String {
    dropFailures.count == 1 ? "Couldn’t open 1 file" : "Couldn’t open \(dropFailures.count) files"
  }
  @Published var wordCount = 0
  @Published var measuringPreview = false
  @Published var browsingScript = false
  @Published var hasRehearsalMark = false
  @Published var active = false
  @Published var running = false
  @Published var pending = false
  @Published var voiceAvailable = false
  @Published var voiceState: VoiceFollowUIState = .hidden
  @Published var voiceLocales: [VoiceLocaleOption] = []
  @Published var voiceLocale = ""
  @Published var voiceInputDevices: [VoiceInputDeviceOption] = []
  /// Selected microphone UID; empty follows the system default input.
  @Published var voiceInputDevice = ""
  @Published var voiceInputNotice = ""
  @Published var voiceActive = false
  @Published var voiceSuspended = false
  @Published var voiceMessage = ""
  @Published var cameraDockWidth = 360.0
  @Published var cameraDockLineCount = CameraDockGeometry.defaultLineCount
  @Published var cameraDockHorizontalNudge = 0.0
  @Published var cameraDockNotchIsland = true
  @Published var cameraDockReady = false
  @Published var dockLive = false
  @Published var cameraDockPlacementPreviewExpanded = false
}

private enum CameraDockReturnSurface {
  case preview(CGSize, wasRunning: Bool)
  case floating(CGSize, wasRunning: Bool)
  case output(String, DisplayPreference?, CGSize, wasRunning: Bool)

  var logicalSize: CGSize {
    switch self {
    case .preview(let size, _), .floating(let size, _), .output(_, _, let size, _): size
    }
  }

  var wasRunning: Bool {
    switch self {
    case .preview(_, let wasRunning), .floating(_, let wasRunning),
      .output(_, _, _, let wasRunning):
      wasRunning
    }
  }
}
@MainActor final class OperatorWindow: NSWindow {
  weak var controller: OperatorWindowController?
  static func acceptsTransport(_ responder: NSResponder?) -> Bool {
    var current = responder
    while let candidate = current {
      if candidate is ActionButton { return true }
      if candidate is NSText || candidate is NSControl
        || candidate is NSHostingView<OperatorControls> || candidate is NSHostingView<StageFooter>
        || candidate is NSHostingView<PanelPace> || candidate is NSHostingView<ScriptTools>
        || candidate is NSHostingView<MicrophoneStrip> || candidate is NSHostingView<FloatingGrip>
      {
        return false
      }
      current = candidate.nextResponder
    }
    return true
  }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown || event.type == .leftMouseDown { controller?.recordInteraction() }
    super.sendEvent(event)
  }
  override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
    let accepted = super.makeFirstResponder(responder)
    if accepted { controller?.recordInteraction() }
    return accepted
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if controller?.handleTourKey(event) == true { return true }
    if event.modifierFlags.contains(.command),
      CommandRouter.route(event, window: self, controller: controller)
    {
      return true
    }
    if event.keyCode == 53, controller?.state.calibrating == true {
      controller?.endCalibration()
      return true
    }
    if event.keyCode == 53, controller?.output != nil || controller?.floating != nil {
      controller?.hideOutput()
      return true
    }
    if event.keyCode == 53, controller?.isFocusMode == true {
      controller?.toggleFocusMode()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func orderOut(_ sender: Any?) {
    if let controller, controller.output == nil, controller.floating == nil {
      controller.perform { try controller.session.pauseSafely("Local preview hidden — paused") }
    }
    super.orderOut(sender)
  }
  override func keyDown(with event: NSEvent) {
    if !CommandRouter.route(event, window: self, controller: controller) {
      super.keyDown(with: event)
    }
  }

}
@MainActor final class DropEditor: NSTextView {
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    refreshAppearanceRendering()
  }
  /// Editor rendering never changes the RTF or contributes an undo operation.
  /// Keep intentionally colored runs unless the surrounding paper obscures them.
  func refreshAppearanceRendering() {
    guard let manager = textLayoutManager, let content = manager.textContentManager else { return }
    applyEditorColors(manager, in: content.documentRange)
    needsDisplay = true
  }
  func installAppearanceRendering() {
    textLayoutManager?.renderingAttributesValidator = { [weak self] manager, fragment in
      self?.applyEditorColors(manager, in: fragment.rangeInElement)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateParagraphIndex(_:)),
      name: NSTextStorage.didProcessEditingNotification, object: textStorage)
    refreshAppearanceRendering()
  }
  @objc private func updateParagraphIndex(_ notification: Notification) {
    if textStorage?.editedMask.contains(.editedCharacters) == true { paragraphStarts = nil }
  }
  private func applyEditorColors(_ manager: NSTextLayoutManager, in range: NSTextRange) {
    guard let content = manager.textContentManager, let storage = textStorage else { return }
    manager.setRenderingAttributes([:], for: range)
    let base = content.documentRange.location
    let start = content.offset(from: base, to: range.location)
    let end = content.offset(from: base, to: range.endLocation)
    guard start >= 0, end <= storage.length, end > start else { return }
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    effectiveAppearance.performAsCurrentDrawingAppearance {
      let paper = PromptInk.rgba(.textBackgroundColor) ?? (dark ? [0, 0, 0, 1] : [1, 1, 1, 1])
      storage.enumerateAttributes(in: NSRange(location: start, length: end - start)) {
        attributes, run, _ in
        let color = attributes[.foregroundColor] as? NSColor ?? .black
        guard let rgb = PromptInk.rgba(color) else { return }
        let substitute: NSColor
        if let highlight = attributes[.backgroundColor] as? NSColor,
          let tint = PromptInk.rgba(highlight)
        {
          func contrast(_ ink: [Double]) -> Double {
            Contrast.worst(
              text: ink, background: paper, windowAlpha: 1, panelAlpha: 1, highlight: tint)
          }
          guard contrast(rgb) < 4.5 else { return }
          substitute = contrast([1, 1, 1, 1]) > contrast([0, 0, 0, 1]) ? .white : .black
        } else {
          let illegible =
            dark ? max(rgb[0], rgb[1], rgb[2]) <= 0.1 : min(rgb[0], rgb[1], rgb[2]) >= 0.9
          guard illegible || rgb[3] < 0.1 else { return }
          substitute = .labelColor
        }
        guard let location = content.location(base, offsetBy: run.location),
          let endLocation = content.location(location, offsetBy: run.length),
          let runRange = NSTextRange(location: location, end: endLocation)
        else { return }
        manager.setRenderingAttributes([.foregroundColor: substitute], for: runRange)
      }
    }
  }
  var onDrop: (([URL]) -> Void)?
  lazy var decoration: EditorDecoration = {
    let view = EditorDecoration()
    view.editor = self
    view.wantsLayer = true
    view.layer?.zPosition = 100
    addSubview(view)
    return view
  }()
  var showsTake = false { didSet { decoration.needsDisplay = true } }
  var currentTakeOffset: Int? { didSet { decoration.needsDisplay = true } }
  private var paragraphStarts: [Int]?
  override func layout() {
    super.layout()
    let inset = CGSize(width: max(32, (bounds.width - 680) / 2), height: 24)
    if textContainerInset != inset { textContainerInset = inset }
    decoration.frame = bounds
    decoration.needsDisplay = true
  }

  static let placeholder = "Type or paste your script…"
  func drawDecorations(_ rect: NSRect) {
    if string.isEmpty && !showsTake {
      Self.placeholder.draw(
        at: NSPoint(x: textContainerOrigin.x + 6, y: textContainerOrigin.y + 2),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.secondaryLabelColor,
        ])
      return
    }
    if paragraphStarts == nil { paragraphStarts = ParagraphIndex.starts(in: string) }
    guard let paragraphStarts, let manager = textLayoutManager,
      let content = manager.textContentManager
    else { return }
    let start =
      manager.textViewportLayoutController.viewportRange?.location ?? content.documentRange.location
    manager.enumerateTextLayoutFragments(from: start, options: []) { fragment in
      var frame = fragment.layoutFragmentFrame.offsetBy(
        dx: self.textContainerOrigin.x, dy: self.textContainerOrigin.y)
      if frame.minY > rect.maxY { return false }
      let offset = content.offset(
        from: content.documentRange.location, to: fragment.rangeInElement.location)
      guard let number = paragraphStarts.firstIndex(of: offset), frame.intersects(rect) else {
        return true
      }
      let next =
        number + 1 < paragraphStarts.count
        ? paragraphStarts[number + 1] : self.string.utf16.count
      let current =
        self.showsTake && self.currentTakeOffset.map { $0 >= offset && $0 < next } == true
      frame.origin.x = 28
      frame.size.width = min(688, self.bounds.width - 32)
      if current {
        NSColor.controlAccentColor.withAlphaComponent(
          NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.16 : 0.07
        ).setFill()
        NSBezierPath(roundedRect: frame.insetBy(dx: 0, dy: -3), xRadius: 4, yRadius: 4).fill()
        NSColor.controlAccentColor.setFill()
        NSRect(x: 28, y: frame.minY, width: 2, height: frame.height).fill()
      }
      (String(number + 1) as NSString).draw(
        at: NSPoint(x: 8, y: frame.minY + 2),
        withAttributes: [
          .font: NSFont.monospacedDigitSystemFont(
            ofSize: 10, weight: current ? .semibold : .regular),
          .foregroundColor: current ? NSColor.labelColor : NSColor.tertiaryLabelColor,
        ])
      return true
    }
  }
  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    sender.draggingPasteboard.canReadObject(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
      ? .copy : super.draggingEntered(sender)
  }
  static func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
    pasteboard.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
  }
  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    let urls = Self.fileURLs(from: sender.draggingPasteboard)
    if !urls.isEmpty, let onDrop {
      onDrop(urls)
      return true
    }
    return super.performDragOperation(sender)
  }
}
@MainActor
final class OperatorWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate,
  NSToolbarDelegate
{
  let script: ScriptDocument
  let state = OperatorState()
  let session = PlaybackSession()
  var voiceCoordinator: VoiceFollowCoordinator?
  let editor = DropEditor(usingTextLayoutManager: true)
  let preview = ScaledPreviewContainer(frame: .zero)
  var output: OutputWindowController?
  var floating: FloatingPrompterWindowController?
  var cameraDock: FloatingPrompterWindowController? {
    floating?.isCameraDock == true ? floating : nil
  }
  var panel: ControlPanelController?
  let readout = TakeReadout()
  private var announcedTransition = OperatorTransition()
  private var announcementQueued = false
  let splitController = NSSplitViewController()
  var inspectorPopover: NSPopover?
  var inspectorItem: NSSplitViewItem?
  static let inspectorMinimumWidth: CGFloat = 1150
  private var balancing = false
  private(set) var isFocusMode = false
  let focusButton = NSButton(title: "Focus Mode", target: nil, action: nil)
  let focusStopButton = NSButton(title: "Stop Take", target: nil, action: nil)
  private var canFitInspector: Bool {
    !isFocusMode && (window?.contentLayoutRect.width ?? 0) >= Self.inspectorMinimumWidth
  }
  private var userCollapsedInspector = UserDefaults.standard.bool(forKey: "inspectorCollapsed")
  var editorWidthConstraint: NSLayoutConstraint?
  var inspectorWidthConstraint: NSLayoutConstraint?
  weak var playToolbarButton: NSButton?
  /// Set before the first tour access. The app uses the standard domain; tests inject a suite.
  var tourDefaults: UserDefaults = .standard
  private var tourStorage: FirstRunTour?
  var tour: FirstRunTour {
    if let tourStorage { return tourStorage }
    let created = FirstRunTour(controller: self, defaults: tourDefaults)
    tourStorage = created
    return created
  }
  /// Idle operator window with no live surface. Camera Dock counts as floating.
  var canPresentTour: Bool {
    window != nil && session.state == .idle && output == nil && floating == nil
  }
  func startTourIfFirstRun() {
    guard window?.isVisible == true else { return }
    tour.start(force: false)
  }
  @objc func welcomeTourAction() {
    if isFocusMode { toggleFocusMode() }
    tour.start(force: true)
  }
  func handleTourKey(_ event: NSEvent) -> Bool { tourStorage?.handleKey(event) == true }
  var previewAspectConstraint: NSLayoutConstraint?
  let previewCaption = NSTextField(labelWithString: "")
  lazy var editorBanner = NSHostingView(rootView: EditorTakeBanner(controller: self))
  var stageView = StudioSurface()
  var transportChrome = NSView()
  var takeBar: NSView?
  var progressTimer: Timer?
  private var displayPreferencesBySelectionKey: [String: DisplayPreference] = [:]
  private var disconnectedDisplayPreference: DisplayPreference?
  private var cameraDockPreferenceCatalog = CameraDockPreferenceCatalog()
  private var cameraDockReturnSurface: CameraDockReturnSurface?
  private var cameraDockShareAcknowledged = false
  var confirmPresentation: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }
  var displayProvider: () -> [DisplayDescriptor] = { DisplayDescriptor.all() }
  var pendingPlay: Bool {
    get { session.deferredStart == .play }
    set {
      if newValue {
        session.deferredStart = .play
      } else if pendingPlay {
        session.deferredStart = nil
      }
    }
  }
  var pendingResume: Bool {
    get { session.deferredStart == .resume }
    set {
      if newValue {
        session.deferredStart = .resume
      } else if pendingResume {
        session.deferredStart = nil
      }
    }
  }
  var pendingAnchor: ReadingAnchor?
  var pendingTimedDuration: Double? { didSet { state.timerPending = pendingTimedDuration != nil } }
  private var timerCreatedTake = false
  var renderGeneration = 0
  var lastPointerTime = CACurrentMediaTime()
  var lastPointer = NSEvent.mouseLocation

  private var replacingEditor = false
  private struct PendingVoiceRequest {
    let intent: VoiceStartIntent
    let resume: Bool
  }
  private var pendingVoiceRequest: PendingVoiceRequest?
  private var sample: ScriptSnapshot?
  private var rehearsalMark: Int?
  private var previewStartOffset: Int?
  private var controlsClosing = false
  private var editingSelection: NSRange?

  private var calibrationPreviewSize: CGSize?
  private let voiceCapability: VoiceFollowPlatformCapability

  init(document: ScriptDocument, voiceCapabilityOverride: VoiceFollowPlatformCapability? = nil) {
    script = document
    voiceCapability = voiceCapabilityOverride ?? Self.currentVoiceCapability()
    let window = OperatorWindow(
      contentRect: NSRect(x: 100, y: 100, width: 1280, height: 800),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false
    )
    super.init(window: window)
    window.controller = self
    window.delegate = self
    window.title = "CueGlass"
    window.subtitle = "On This Mac"
    window.minSize = CGSize(width: 980, height: 640)
    window.toolbarStyle = .unified
    state.style = script.model.readingStyle
    if let data = UserDefaults.standard.data(forKey: "cameraDockPreferences") {
      do {
        cameraDockPreferenceCatalog = try JSONDecoder().decode(
          CameraDockPreferenceCatalog.self, from: data)
      } catch {
        session.message =
          "Camera Dock settings could not be read (\(error)). Defaults will be used."
      }
    }
    state.speed = script.model.preferredSpeedLinesPerMinute
    if let value = UserDefaults.standard.object(forKey: "maximumLPM") as? Double {
      state.maximum = min(240, max(10, value))
    }
    session.configuredMax = state.maximum
    state.countdown = UserDefaults.standard.integer(forKey: "countdown")
    if ![0, 3, 5, 10].contains(state.countdown) { state.countdown = 0 }
    loadOperatorPreferences()
    NotificationCenter.default.addObserver(
      self, selector: #selector(loadOperatorPreferences),
      name: OperatorPreferences.didChange, object: nil)
    state.onShowControls = { [weak self] in self?.restoreChrome() }
    if let value = UserDefaults.standard.object(forKey: "floatingOpacity") as? Double {
      state.floatingOpacity = min(1, max(0.3, value))
    }
    state.clickThrough = UserDefaults.standard.bool(forKey: "clickThrough")
    if UserDefaults.standard.object(forKey: "overFullScreen") != nil {
      state.overFullScreen = UserDefaults.standard.bool(forKey: "overFullScreen")
    }
    editor.isRichText = true
    editor.usesFindBar = true
    editor.isIncrementalSearchingEnabled = true
    editor.allowsUndo = true
    editor.isVerticallyResizable = true
    editor.isHorizontallyResizable = false
    editor.autoresizingMask = [.width]
    editor.textContainer?.widthTracksTextView = true
    editor.textContainer?.heightTracksTextView = false
    editor.textContainerInset = CGSize(width: 32, height: 24)
    editor.delegate = self
    editor.font = .systemFont(ofSize: 15)
    let typingParagraph = NSMutableParagraphStyle()
    typingParagraph.minimumLineHeight = 22
    typingParagraph.maximumLineHeight = 22
    editor.typingAttributes = [
      .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.textColor,
      .paragraphStyle: typingParagraph,
    ]
    editor.registerForDraggedTypes([.fileURL])
    editor.onDrop = { [weak self] in self?.openDrop($0) }
    editor.setAccessibilityLabel("Script editor")
    editor.setAccessibilityHelp(DropEditor.placeholder)
    editor.textStorage?.setAttributedString(script.source)
    editor.installAppearanceRendering()
    let editorController = NSViewController()
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.borderType = .noBorder
    scroll.documentView = editor
    // The locked-take notice sits over the page it locks (Quiet Studio ①/④), not in the stage.
    editorBanner.isHidden = true
    editorBanner.setContentHuggingPriority(.required, for: .vertical)
    editorBanner.setContentCompressionResistancePriority(.required, for: .vertical)
    // The banner never drives the pane's minimum width; it truncates instead.
    editorBanner.setContentCompressionResistancePriority(
      NSLayoutConstraint.Priority(1), for: .horizontal)
    let tools = NSHostingView(rootView: ScriptTools(state: state, controller: self))
    tools.setContentHuggingPriority(.required, for: .vertical)
    tools.setContentCompressionResistancePriority(.required, for: .vertical)
    tools.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let editorColumn = NSStackView(views: [editorBanner, scroll, tools])
    editorColumn.orientation = .vertical
    editorColumn.spacing = 0
    editorColumn.alignment = .width
    editorColumn.translatesAutoresizingMaskIntoConstraints = false
    editorBanner.translatesAutoresizingMaskIntoConstraints = false
    tools.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      tools.leadingAnchor.constraint(equalTo: editorColumn.leadingAnchor),
      tools.trailingAnchor.constraint(equalTo: editorColumn.trailingAnchor),
      editorBanner.leadingAnchor.constraint(equalTo: editorColumn.leadingAnchor),
      editorBanner.trailingAnchor.constraint(equalTo: editorColumn.trailingAnchor),
    ])
    editorController.view = editorColumn
    let editorItem = NSSplitViewItem(viewController: editorController)
    editorItem.minimumThickness = 320
    editorItem.canCollapse = true
    editorItem.collapseBehavior = .useConstraints
    editorItem.canCollapseFromWindowResize = false
    editorItem.holdingPriority = NSLayoutConstraint.Priority(480)
    let stage = NSViewController()
    stage.view = stageView
    stageView.wantsLayer = true
    stageView.layer?.backgroundColor =
      NSColor(srgbRed: 0.086, green: 0.086, blue: 0.094, alpha: 1).cgColor
    let bar = NSHostingView(rootView: StageReadout(readout: readout))
    let footer = NSHostingView(rootView: StageFooter(state: state, controller: self))
    takeBar = bar
    bar.sizingOptions = []
    footer.sizingOptions = [.intrinsicContentSize]
    bar.appearance = NSAppearance(named: .darkAqua)
    footer.appearance = NSAppearance(named: .darkAqua)
    preview.wantsLayer = true
    preview.layer?.cornerRadius = 8
    preview.layer?.masksToBounds = true
    transportChrome = footer
    footer.setContentHuggingPriority(.required, for: .vertical)
    footer.setContentCompressionResistancePriority(.init(495), for: .vertical)
    footer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    previewCaption.font = .systemFont(ofSize: 13, weight: .medium)
    // The caption truncates before it widens the stage.
    previewCaption.lineBreakMode = .byTruncatingTail
    previewCaption.maximumNumberOfLines = 1
    previewCaption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    previewCaption.appearance = NSAppearance(named: .darkAqua)
    previewCaption.textColor = .labelColor
    focusButton.action = #selector(toggleFocusMode)
    focusStopButton.action = #selector(stopTakeAction)
    focusStopButton.isHidden = true
    focusStopButton.toolTip = "End playback and return to editing."
    let focusControls = NSStackView(views: [focusStopButton, focusButton])
    focusControls.appearance = NSAppearance(named: .darkAqua)
    for button in [focusButton, focusStopButton] {
      button.target = self
      button.bezelStyle = .rounded
      button.controlSize = .small
      button.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    focusButton.toolTip = "Enlarge the preview by hiding the script and inspector."
    let aspect = preview.heightAnchor.constraint(
      equalTo: preview.widthAnchor, multiplier: 9.0 / 16.0)
    previewAspectConstraint = aspect
    let preferredPreviewWidth = preview.widthAnchor.constraint(
      equalTo: stageView.widthAnchor, constant: -32)
    // Scale inside the existing window before asking a side pane or the
    // window itself to grow. Live notices and Focus Mode must fit in place.
    preferredPreviewWidth.priority = .init(470)
    for view in [bar, preview, previewCaption, focusControls, footer] {
      view.translatesAutoresizingMaskIntoConstraints = false
      stageView.addSubview(view)
    }
    NSLayoutConstraint.activate([
      bar.topAnchor.constraint(equalTo: stageView.safeAreaLayoutGuide.topAnchor),
      bar.leadingAnchor.constraint(equalTo: stageView.leadingAnchor),
      // Keep the readout clear of the inspector split column's native divider,
      // which can extend several points into the stage on newer macOS releases.
      bar.trailingAnchor.constraint(equalTo: stageView.trailingAnchor, constant: -8),
      bar.heightAnchor.constraint(equalToConstant: 64),
      footer.leadingAnchor.constraint(equalTo: stageView.leadingAnchor),
      footer.trailingAnchor.constraint(equalTo: stageView.trailingAnchor),
      footer.topAnchor.constraint(equalTo: focusControls.bottomAnchor, constant: 2),
      footer.bottomAnchor.constraint(lessThanOrEqualTo: stageView.bottomAnchor),
      footer.heightAnchor.constraint(greaterThanOrEqualToConstant: 82),
      preview.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 10),
      aspect,
      focusControls.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: 12),
      focusControls.trailingAnchor.constraint(equalTo: stageView.trailingAnchor, constant: -16),
      previewCaption.centerYAnchor.constraint(equalTo: focusControls.centerYAnchor),
      previewCaption.leadingAnchor.constraint(equalTo: stageView.leadingAnchor, constant: 16),
      previewCaption.trailingAnchor.constraint(
        lessThanOrEqualTo: focusControls.leadingAnchor, constant: -10),
      preferredPreviewWidth,
      preview.centerXAnchor.constraint(equalTo: stageView.centerXAnchor),
      preview.leadingAnchor.constraint(greaterThanOrEqualTo: stageView.leadingAnchor, constant: 16),
      preview.trailingAnchor.constraint(lessThanOrEqualTo: stageView.trailingAnchor, constant: -16),
    ])
    let stageItem = NSSplitViewItem(viewController: stage)
    stageItem.minimumThickness = 420
    stageItem.holdingPriority = .defaultLow
    let inspector = NSViewController()
    inspector.view = NSView()
    let inspectorHost = NSHostingView(rootView: OperatorControls(state: state, controller: self))
    inspectorHost.sizingOptions = []
    inspectorHost.translatesAutoresizingMaskIntoConstraints = false
    inspector.view.addSubview(inspectorHost)
    NSLayoutConstraint.activate([
      inspectorHost.leadingAnchor.constraint(equalTo: inspector.view.leadingAnchor),
      inspectorHost.trailingAnchor.constraint(equalTo: inspector.view.trailingAnchor),
      inspectorHost.topAnchor.constraint(equalTo: inspector.view.safeAreaLayoutGuide.topAnchor),
      inspectorHost.bottomAnchor.constraint(equalTo: inspector.view.bottomAnchor),
    ])
    let item = NSSplitViewItem(inspectorWithViewController: inspector)
    item.minimumThickness = 260
    item.maximumThickness = 320
    let editorWidth = editorController.view.widthAnchor.constraint(equalToConstant: 420)
    editorWidth.priority = NSLayoutConstraint.Priority(490)
    editorWidth.isActive = true
    editorWidthConstraint = editorWidth
    let inspectorWidth = inspector.view.widthAnchor.constraint(equalToConstant: 280)
    inspectorWidth.priority = NSLayoutConstraint.Priority(490)
    inspectorWidth.isActive = true
    inspectorWidthConstraint = inspectorWidth
    item.collapseBehavior = .useConstraints
    item.canCollapse = true
    item.canCollapseFromWindowResize = true
    inspectorItem = item
    splitController.addSplitViewItem(editorItem)
    splitController.addSplitViewItem(stageItem)
    splitController.addSplitViewItem(item)
    window.contentViewController = splitController
    window.minSize = CGSize(width: 980, height: 640)
    item.isCollapsed = userCollapsedInspector
    let toolbar = NSToolbar(identifier: "CueGlassToolbar")
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.centeredItemIdentifiers = [.init("transport")]
    window.toolbar = toolbar
    window.minSize = CGSize(width: 980, height: 640)
    window.setFrame(CGRect(x: 100, y: 100, width: 1280, height: 800), display: false)
    window.center()
    window.contentView?.layoutSubtreeIfNeeded()
    balancePanes()
    preview.reflection.viewport.driver = DisplayLinkDriver(
      viewport: preview.reflection.viewport, session: session)
    preview.reflection.viewport.driver?.onError = { [weak self] in self?.present($0) }
    session.onChange = { [weak self] in self?.refresh() }
    if #available(macOS 26.0, *), voiceCapability.allowsVoiceFollow {
      let coordinator = VoiceFollowCoordinator(
        session: session, source: SpeechVoiceSource(),
        usageDescription: {
          Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") as? String
        })
      voiceCoordinator = coordinator
      state.voiceAvailable = true
      coordinator.onChange = { [weak self] in self?.syncVoiceState() }
      coordinator.onStopFollowing = { [weak self] in self?.stopVoiceFollow() }
      coordinator.onStopTake = { [weak self] in self?.stop() }
      Task { await coordinator.refreshAvailability() }
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(editorDidScroll),
      name: NSScrollView.willStartLiveScrollNotification,
      object: scroll)
    NotificationCenter.default.addObserver(
      self, selector: #selector(documentChanged), name: ScriptDocument.replaced, object: script)
    NotificationCenter.default.addObserver(
      self, selector: #selector(screensChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(accountChanged), name: .NSUbiquityIdentityDidChange, object: nil)
    for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(sleeping), name: name, object: nil)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(editorUndoChanged(_:)),
      name: Notification.Name.NSUndoManagerDidUndoChange, object: editor.undoManager)
    NotificationCenter.default.addObserver(
      self, selector: #selector(editorUndoChanged(_:)),
      name: Notification.Name.NSUndoManagerDidRedoChange, object: editor.undoManager)
    NotificationCenter.default.addObserver(
      self, selector: #selector(editorUndoGroupClosed(_:)),
      name: Notification.Name.NSUndoManagerDidCloseUndoGroup, object: editor.undoManager)
    CommandRouter.load()
    NotificationCenter.default.addObserver(
      self, selector: #selector(shortcutsChanged), name: CommandRouter.didChange, object: nil)
    refreshScreens()
    refreshCameraDockPreferencesForTarget()
    render()
    refresh()
    Task { await script.refreshCloudStatus() }
  }
  required init?(coder: NSCoder) { fatalError("Use init(document:)") }

  override func windowTitle(forDocumentDisplayName displayName: String) -> String {
    let title = super.windowTitle(forDocumentDisplayName: displayName)
    return script.isImportedDraft ? title + " — Imported" : title
  }

  private static func currentVoiceCapability() -> VoiceFollowPlatformCapability {
    let majorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    if #available(macOS 26.0, *) {
      return VoiceFollowPlatformCapability(
        majorVersion: majorVersion, speechTranscriberAvailable: SpeechTranscriber.isAvailable)
    }
    return VoiceFollowPlatformCapability(
      majorVersion: majorVersion, speechTranscriberAvailable: false)
  }

  func present(_ error: Error) {
    let nsError = error as NSError
    state.blockedByOtherScript = nsError.domain == "CueGlass" && nsError.code == 2
    state.status = error.localizedDescription
    restoreChrome()
  }
  func showActiveScript() {
    if let owner = PresentationCoordinator.shared.owner, owner !== self {
      owner.window?.deminiaturize(nil)
      owner.window?.makeKeyAndOrderFront(nil)
      owner.focusPreview()
    } else {
      state.blockedByOtherScript = false
      refresh()
    }
  }
  func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { script.undoManager }
  func perform(_ work: () throws -> Void) {
    do { try work() } catch let error as NSError { present(error) }
  }
  @objc func focusPreview() {
    window?.makeFirstResponder(preview)
    restoreChrome()
  }
  func toggle() {
    if session.transportAction == .restart {
      restart()
      return
    }
    if session.transportAction == .playForward {
      perform { try session.reverse() }
    }
    if session.state == .running || session.state == .countingDown {
      perform { try session.pause() }
      return
    }
    if cameraDock != nil { state.cameraDockReady = false }
    if session.voiceSessionActive {
      if voiceCoordinator?.isCommandPaused == true {
        startVoiceFollow(resume: true)
      } else if session.voiceSuspended {
        startVoiceFollow(resume: true)
      } else {
        perform { try session.toggle(script) }
      }
      return
    }
    perform {
      try claimAndPrepare()
      focusPreview()
      if session.measuring {
        session.invalidateVoiceStartIntent("Play or Pause")
        pendingVoiceRequest = nil
        if pendingResume {
          pendingResume = false
          pendingPlay = false
        } else {
          pendingPlay.toggle()
        }
        session.message =
          pendingPlay
          ? "Measuring script… will start when ready" : "Measuring script… start cancelled"
        refresh()
        return
      }
      session.countdownSeconds = state.countdown
      try session.toggle(script)
      refresh()
    }
  }
  /// Manual takeover without a transport command: pauses a running take, cancels queued
  /// playback and any pending or spoken-paused Follow Voice activation, and closes its
  /// microphone. The position is kept; only an explicit Play or Resume starts again.
  func takeManualControl(_ reason: String) {
    pendingPlay = false
    pendingResume = false
    pendingVoiceRequest = nil
    state.cameraDockReady = false
    if session.state == .running || session.state == .countingDown {
      perform { try session.pause() }
    } else {
      session.suspendVoiceForManualControl(reason)
    }
    refresh()
  }
  func stop() {
    let returningToEditor = session.state != .idle
    state.browsingScript = false
    endCalibration()
    pendingVoiceRequest = nil
    voiceCoordinator?.stop()
    hideOutput()
    panel?.close()
    panel = nil
    pendingPlay = false
    pendingResume = false
    pendingAnchor = nil
    state.cameraDockReady = false
    pendingTimedDuration = nil
    timerCreatedTake = false
    state.timingError = nil
    session.measuring = false
    previewStartOffset = nil
    session.stop()
    preview.reflection.viewport.apply(position: 0)
    PresentationCoordinator.shared.release(self)
    state.style = script.model.readingStyle
    session.style = state.style
    render(reusingLocalLayout: true)
    refresh()
    if returningToEditor, !controlsClosing {
      if isFocusMode { toggleFocusMode() }
      window?.makeFirstResponder(editor)
      if let selection = editingSelection, NSMaxRange(selection) <= editor.string.utf16.count {
        editor.setSelectedRange(selection)
        editor.scrollRangeToVisible(selection)
      }
    }
    editingSelection = nil
  }
  func restart() {
    cancelPendingNavigation()
    perform {
      try session.restart()
      applyCurrentPosition()
      refresh()
    }
  }
  func adjustSpeed(_ delta: Double) { setSpeed(min(state.maximum, max(2, state.speed + delta))) }
  func setSpeed(_ value: Double) {
    perform {
      state.timingError = nil
      timerCreatedTake = false
      let cancelsPendingTimedScroll = pendingTimedDuration != nil
      let hasActiveTimedScroll = session.timedDuration != nil
      try session.speed(value)
      state.speed = session.preferredLPM
      pendingTimedDuration = nil
      if cancelsPendingTimedScroll && !hasActiveTimedScroll {
        session.message = "Timed Scrolling request canceled by manual pace change"
      }
      script.setPreferredSpeed(session.preferredLPM)
      refresh()
    }
  }
  func changeStyle(_ style: ReadingStyle) {
    perform {
      let style = try ScriptFileCodec.validatedStyle(style)
      let old = state.style
      let affectsLayout = styleAffectsLayout(from: old, to: style)
      if !affectsLayout {
        state.style = style
        session.style = style
        replacingEditor = true
        script.setStyle(style)
        replacingEditor = false
        updateAidsWithoutRelayout(style)
        refresh()
        return
      }
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = false
      state.style = style
      session.style = style
      replacingEditor = true
      script.setStyle(style)
      replacingEditor = false
      render()
      if session.state != .idle { session.message = "Paused for layout change" }
      refresh()
      if let name = style.fontIdentifier, NSFont(name: name, size: style.fontSize) == nil {
        state.status = "Font unavailable — using the system font"
      }
    }
  }
  /// Colour and guide edits recolour every live surface in place. The Dock decides whether
  /// its text panel shows from the background, so it refreshes that decision here too.
  private func updateAidsWithoutRelayout(_ style: ReadingStyle) {
    preview.reflection.viewport.updateAids(style)
    output?.reflection.viewport.updateAids(style)
    floating?.updateAids(style)
    updatePresentationBackground(style)
  }
  private func styleAffectsLayout(from old: ReadingStyle, to style: ReadingStyle) -> Bool {
    old.mode != style.mode || old.fontIdentifier != style.fontIdentifier
      || old.fontWeight != style.fontWeight || old.systemDesign != style.systemDesign
      || old.fontSize != style.fontSize || old.lineHeightMultiplier != style.lineHeightMultiplier
      || old.paragraphSpacing != style.paragraphSpacing
      || old.columnWidthFraction != style.columnWidthFraction
      || old.sideMarginFraction != style.sideMarginFraction
      || old.readingGuideFraction != style.readingGuideFraction
  }
  private func syncStyleAfterUndo() {
    let style = script.model.readingStyle
    let old = state.style
    guard old != style else { return }
    let affectsLayout = styleAffectsLayout(from: old, to: style)
    if affectsLayout, session.state != .idle {
      perform {
        try session.pause()
        preservePreparationAnchor()
        pendingPlay = false
        pendingResume = false
        state.style = style
        session.style = style
        script.notice = PresentationFont.notice(style) ?? ""
        render()
        session.message = "Paused for layout change"
        refresh()
      }
      return
    }
    state.style = style
    session.style = style
    if affectsLayout {
      render()
    } else {
      updateAidsWithoutRelayout(style)
    }
    script.notice = PresentationFont.notice(style) ?? ""
    refresh()
  }
  func enableTimedScrolling(seconds: Double) {
    let newTake = session.state == .idle
    do {
      try claimAndPrepare()
      state.timingError = nil
      timerCreatedTake = newTake || (pendingTimedDuration != nil && timerCreatedTake)
      if session.measuring {
        session.invalidateVoiceStartIntent("Timed Scrolling")
        pendingVoiceRequest = nil
        pendingTimedDuration = seconds
        session.message = "Measuring script… Timed Scrolling will be set when ready"
        refresh()
        return
      }
      _ = applyTimedScrolling(seconds)
    } catch { present(error) }
  }
  private func applyTimedScrolling(_ seconds: Double) -> Bool {
    pendingTimedDuration = nil
    let wasNew = timerCreatedTake
    timerCreatedTake = false
    do {
      try session.enableTimed(seconds: seconds)
      refresh()
      return true
    } catch {
      let hint = durationHint()
      if wasNew && output == nil && floating == nil { stop() }
      let message = [error.localizedDescription, hint].compactMap { $0 }.joined(separator: " ")
      state.timingError = message
      setPersistentStatus(message)
      return false
    }
  }
  func turnOffTimedScrolling() {
    let abandon =
      pendingTimedDuration != nil && timerCreatedTake && output == nil && floating == nil
    pendingTimedDuration = nil
    timerCreatedTake = false
    state.timingError = nil
    if abandon {
      stop()
    } else {
      perform {
        try session.disableTimed(restoring: script.model.preferredSpeedLinesPerMinute)
        setPersistentStatus("Timed Scrolling off")
      }
    }
  }
  private func durationHint() -> String? {
    guard !state.measuringPreview, let range = session.durationRange else { return nil }
    let minimum = ceil(range.lowerBound)
    let maximum = floor(range.upperBound)
    guard minimum <= maximum else { return "Choose a shorter passage or adjust the maximum pace." }
    if minimum == maximum { return "Choose \(Int(minimum)) s." }
    return "Choose \(Int(minimum).formatted()) to \(Int(maximum).formatted()) seconds."
  }
  private func canBeginTake() -> Bool {
    guard session.snapshot == nil && !script.hasReadableSource else { return true }
    window?.makeFirstResponder(editor)
    present(ScriptDocument.emptyScriptError)
    return false
  }
  private func claimAndPrepare() throws {
    endCalibration()
    guard canBeginTake() else { throw ScriptDocument.emptyScriptError }
    try PresentationCoordinator.shared.claim(self)
    state.blockedByOtherScript = false
    do {
      if session.state == .idle {
        editingSelection = editor.selectedRange()
        let anchor =
          sample?.revision == script.revision && authoritative.currentPosition > 0
          ? authoritative.captureAnchor() : nil
        try session.prepare(script)
        if let id = session.snapshot?.id {
          if let offset = previewStartOffset {
            pendingAnchor = ReadingAnchor(snapshotID: id, utf16Offset: offset)
          } else if let anchor {
            pendingAnchor = ReadingAnchor(
              snapshotID: id, utf16Offset: anchor.utf16Offset,
              intraLineFraction: anchor.intraLineFraction)
          } else {
            pendingAnchor = nil
          }
        }
        previewStartOffset = nil
        state.measuringPreview = false
        render(reusingLocalLayout: true)
        focusPreview()
      }
    } catch {
      if session.state == .idle { PresentationCoordinator.shared.release(self) }
      throw error
    }
  }
  func startVoiceFollow(resume: Bool = false) {
    guard let coordinator = voiceCoordinator else { return }
    if resume, coordinator.isCommandPaused {
      coordinator.resumeSpokenCommandPause()
      return
    }
    do {
      try claimAndPrepare()
      if !session.voiceSessionActive,
        session.state == .running || session.state == .countingDown
      {
        try session.pause()
      }
    } catch {
      present(error)
      return
    }
    // Follow Voice supersedes actions queued during measurement; otherwise they are replayed
    // first when measurement completes and can invalidate the new voice-start intent.
    pendingPlay = false
    pendingResume = false
    pendingTimedDuration = nil
    guard let intent = session.beginVoiceStartIntent() else { return }
    let request = PendingVoiceRequest(intent: intent, resume: resume)
    if session.measuring {
      pendingVoiceRequest = request
      state.status = "Measuring script… Follow Voice will start when ready"
      return
    }
    beginVoiceFollow(coordinator, request: request)
  }
  private func beginVoiceFollow(
    _ coordinator: VoiceFollowCoordinator, request: PendingVoiceRequest
  ) {
    guard session.isCurrentVoiceStartIntent(request.intent),
      let snapshot = session.snapshot, let lineTable = authoritative.voiceLineTable
    else {
      state.status = "Text layout is not ready for Follow Voice"
      return
    }
    let index = ScriptIndex(text: snapshot.attributed.string)
    let initialOffset = authoritative.captureAnchor()?.utf16Offset ?? 0
    let resolveStart: @MainActor () -> Int? = { [weak self] in
      guard let self, self.session.isCurrentVoiceStartIntent(request.intent),
        self.session.snapshot?.id == snapshot.id
      else { return nil }
      let offset = self.authoritative.captureAnchor()?.utf16Offset ?? initialOffset
      return index.tokens.lastIndex { $0.range.lowerBound <= offset } ?? -1
    }
    guard resolveStart() != nil else { return }
    Task {
      if request.resume {
        await coordinator.resume(
          snapshot: snapshot, lineTable: lineTable, intent: request.intent,
          resolveStart: resolveStart)
      } else {
        await coordinator.start(
          snapshot: snapshot, lineTable: lineTable, intent: request.intent,
          resolveStart: resolveStart)
      }
    }
  }
  func installVoiceModel() {
    guard let coordinator = voiceCoordinator else { return }
    Task { await coordinator.installMissingModel() }
  }
  func cancelVoiceModelInstallation() { voiceCoordinator?.cancelInstallation() }
  func refreshVoiceAvailability() {
    guard let coordinator = voiceCoordinator else { return }
    Task { await coordinator.refreshAvailability() }
  }
  func stopVoiceFollow() {
    pendingVoiceRequest = nil
    voiceCoordinator?.stop()
  }
  func openMicrophoneSettings() { voiceCoordinator?.openMicrophoneSettings() }
  func selectVoiceLocale(_ identifier: String) { voiceCoordinator?.selectLocale(identifier) }
  func selectVoiceInputDevice(_ uid: String) {
    voiceCoordinator?.selectInputDevice(uid: uid.isEmpty ? nil : uid)
  }
  private func syncVoiceState() {
    guard let coordinator = voiceCoordinator else { return }
    state.voiceState = coordinator.state
    state.voiceLocales = coordinator.locales
    state.voiceLocale = coordinator.selectedLocaleIdentifier
    state.voiceInputDevices = coordinator.inputDevices
    state.voiceInputDevice = coordinator.selectedInputDeviceUID ?? ""
    state.voiceInputNotice = coordinator.inputRouteNotice ?? ""
    state.voiceActive = coordinator.isActive
    state.voiceSuspended = coordinator.isSuspended
    state.voiceMessage = voiceMessage(for: coordinator.state)
    panel?.showMicrophoneStatus(state.voiceState.microphoneLabel != nil)
    if state.voiceState.microphoneLabel != nil { restoreChrome() }
    scheduleTransitionAnnouncement()
  }
  private func voiceMessage(for state: VoiceFollowUIState) -> String {
    switch state {
    case .hidden: ""
    case .checking: "Checking supported languages and the on-device speech model…"
    case .unavailable: "Speech transcription is unavailable on this Mac."
    case .unsupportedLocale: "The selected language is not supported on this Mac."
    case .needsModel: "The selected Apple speech model needs to be installed with your consent."
    case .downloading(let progress): "Installing speech model · \(Int(progress * 100))%"
    case .waitingForModel:
      "macOS is still downloading the speech model or waiting for network conditions. Check again shortly."
    case .ready:
      "English is the validated language. Other supported languages depend on macOS. Audio stays on this Mac and is not recorded."
    case .requestingMicrophone: "Waiting for microphone permission…"
    case .microphoneDenied:
      "Microphone access is off. Allow CueGlass in Privacy & Security → Microphone, then try again."
    case .starting: "Starting on-device speech analysis…"
    case .listening: "Listening · audio is not recorded"
    case .holding(let reason): reason
    case .commandPaused:
      "Say “CueGlass, resume” or “Prompter, resume” to continue."
    case .suspended(let reason): "Following paused · \(reason)"
    case .failed(let message): message
    }
  }
  var authoritative: PrompterViewport {
    output?.reflection.viewport ?? floating?.reflection.viewport ?? preview.reflection.viewport
  }
  private func updatePresentationBackground(_ style: ReadingStyle) {
    let color = PresentationBuilder.color(style.backgroundRGBA)
    preview.layer?.backgroundColor = color.cgColor
    output?.window?.backgroundColor = color
  }
  func render(reusingLocalLayout: Bool = false) {
    guard !controlsClosing else { return }
    renderGeneration += 1
    let generation = renderGeneration
    let snapshot: ScriptSnapshot
    if let take = session.snapshot {
      state.measuringPreview = false
      snapshot = take
    } else {
      if sample?.revision != script.revision {
        clearRehearsalMark()
        session.clearPreview()
      } else if authoritative.currentPosition > 0, previewStartOffset == nil {
        previewStartOffset = authoritative.captureAnchor()?.utf16Offset
      }
      snapshot = ScriptSnapshot(
        id: UUID(), documentID: script.model.documentID, revision: script.revision,
        attributed: script.source.copy() as! NSAttributedString)
      sample = snapshot
    }
    let style = session.state == .idle ? state.style : session.style
    if reusingLocalLayout, output == nil, floating == nil,
      let layout = preview.reflection.viewport.reuseLocalLayout(
        for: snapshot, style: style, size: session.logicalSize)
    {
      pendingAnchor = nil
      state.measuringPreview = false
      if session.state == .idle { session.preferredLPM = script.model.preferredSpeedLinesPerMinute }
      perform {
        try session.updateLayout(
          end: layout.end, paragraphs: layout.paragraphs, wordCount: layout.words,
          lineCount: layout.lines, position: authoritative.currentPosition)
        applyCurrentPosition()
      }
      return
    }
    if let cameraDock {
      if let size = cameraDock.updateCameraDockPresentation(style: style) {
        session.logicalSize = size
      } else {
        cameraDockPlacementUnavailable()
      }
    }
    preview.logicalSize = session.logicalSize
    updatePresentationBackground(style)
    updatePlacementMapPreview()
    preview.placementMapView.isHidden = true
    if session.logicalSize.width > 0, session.logicalSize.height > 0 {
      previewAspectConstraint?.isActive = false
      previewAspectConstraint = preview.heightAnchor.constraint(
        equalTo: preview.widthAnchor,
        multiplier: session.logicalSize.height / session.logicalSize.width)
      previewAspectConstraint?.isActive = true
    }
    updatePreviewCaption()
    // While Camera Dock is active the editor preview mirrors the Dock's reading layout:
    // centred paragraphs, the wider column, and the reading line in the vertical centre.
    let dockLayout = cameraDock?.dockLayout
    preview.reflection.viewport.centersText = dockLayout != nil
    preview.reflection.viewport.columnWidthFractionOverride =
      dockLayout == nil ? nil : CameraDockGeometry.textColumnFraction
    preview.reflection.viewport.configure(
      snapshot: snapshot, style: style, size: session.logicalSize,
      guideFractionOverride: dockLayout?.guideFraction)
    state.wordCount = preview.reflection.viewport.metrics.wordCount
    output?.reflection.viewport.configure(
      snapshot: snapshot, style: style, size: session.logicalSize)
    floating?.root?.logicalSize = session.logicalSize
    floating?.reflection.viewport.configure(
      snapshot: snapshot, style: style, size: session.logicalSize,
      guideFractionOverride: dockLayout?.guideFraction,
      fadesTopEdge: cameraDock == nil)
    if state.highContrastText { updatePromptContrast() }
    for (viewport, reflection) in [
      (preview.reflection.viewport, preview.reflection),
      (output?.reflection.viewport, output?.reflection),
      (floating?.reflection.viewport, floating?.reflection),
    ] {
      viewport?.onScrub = { [weak self, weak viewport, weak reflection] event in
        guard let self, let viewport else { return }
        let scale = viewport.convert(CGSize(width: 1, height: 1), to: nil).height
        self.scrub(
          delta: ScrubGate.delta(
            rawY: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas,
            lineAdvance: self.session.lineAdvance, scale: abs(scale),
            verticalReflection: reflection?.vertical == true),
          momentum: !event.momentumPhase.isEmpty)
      }
    }
    reflect()
    preview.layoutSubtreeIfNeeded()
    applyCurrentPosition()
    if session.snapshot == nil {
      measurePreview(generation: generation, snapshot: snapshot)
    } else {
      session.measuring = true
      let measured = authoritative
      measured.measureSettledLayout { [weak self] end, paragraphs, words, lines in
        guard let self, self.renderGeneration == generation else { return }
        guard measured === self.authoritative else { return self.render() }
        self.session.measuring = false
        self.perform {
          _ = self.authoritative.captureAnchor()
          let position = self.pendingAnchor.flatMap { self.authoritative.restore($0) }
          self.pendingAnchor = nil
          try self.session.updateLayout(
            end: end, paragraphs: paragraphs, wordCount: words, lineCount: lines,
            position: position)
          self.applyCurrentPosition()
        }
        if let seconds = self.pendingTimedDuration {
          guard self.applyTimedScrolling(seconds) else {
            self.pendingPlay = false
            self.pendingResume = false
            self.refresh()
            return
          }
        }
        if self.pendingResume {
          self.pendingResume = false
          self.resumeAfterMeasurement()
        } else if self.pendingPlay {
          self.pendingPlay = false
          self.toggle()
        }
        if let request = self.pendingVoiceRequest {
          self.pendingVoiceRequest = nil
          if self.session.isCurrentVoiceStartIntent(request.intent),
            let coordinator = self.voiceCoordinator
          {
            self.beginVoiceFollow(coordinator, request: request)
          }
        }
        self.refresh()
      }
    }
  }
  private func measurePreview(generation: Int, snapshot: ScriptSnapshot) {
    guard output == nil, floating == nil, !state.calibrating else { return }
    let viewport = preview.reflection.viewport
    state.measuringPreview = state.wordCount > 0
    guard state.measuringPreview else {
      session.clearPreview()
      updateReadout()
      return
    }
    viewport.measureSettledLayout { [weak self, weak viewport] end, paragraphs, words, lines in
      guard let self, let viewport, self.session.state == .idle,
        generation == self.renderGeneration, snapshot.revision == self.script.revision
      else { return }
      self.state.measuringPreview = false
      self.perform {
        let position = self.previewStartOffset.flatMap {
          viewport.restore(ReadingAnchor(snapshotID: snapshot.id, utf16Offset: $0))
        }
        self.previewStartOffset = nil
        self.session.style = self.state.style
        self.session.preferredLPM = self.script.model.preferredSpeedLinesPerMinute
        try self.session.updateLayout(
          end: end, paragraphs: paragraphs, wordCount: words,
          lineCount: lines, position: position)
        self.applyCurrentPosition()
      }
    }
  }

  func applyCurrentPosition() {
    perform {
      let p = try session.position(at: session.effectiveTime)
      preview.reflection.viewport.apply(position: p)
      output?.reflection.viewport.apply(position: p)
      floating?.reflection.viewport.apply(position: p)
      updateEditorParagraph()
    }
  }
  @objc private func loadOperatorPreferences() {
    let preferences = OperatorPreferences.shared
    state.fineStep = preferences.fineStep
    state.jumpStep = preferences.jumpStep
    state.hideControls = preferences.hideControls
  }
  @objc private func shortcutsChanged() {
    refresh()
    tourStorage?.refreshHints()
  }
  func refresh() {
    syncVoiceState()
    state.active = session.state != .idle
    state.empty = !state.active && !script.hasReadableSource
    state.canInsertSample = script.source.length == 0
    focusButton.isEnabled = !state.empty || isFocusMode
    focusStopButton.isHidden = !isFocusMode || !state.active
    preview.showsEmptyState = state.empty && !state.calibrating
    if state.empty && isFocusMode && !controlsClosing { toggleFocusMode() }
    state.running = session.state == .running || session.state == .countingDown
    state.pending = session.pendingRevision
    state.action = session.transportAction
    state.timedDuration = session.timedDuration
    state.durationHint = durationHint()
    for viewport in [
      preview.reflection.viewport, output?.reflection.viewport,
      floating?.reflection.viewport,
    ].compactMap({ $0 }) {
      viewport.showCountdown(session.countdownDigit)
    }
    floating?.root?.updateCameraDockControls()
    if state.active && editor.isEditable { editor.breakUndoCoalescing() }
    script.scriptUndo?.sourceLocked = state.active
    editor.isEditable = !state.active
    editor.showsTake = state.active
    editorBanner.isHidden = !state.active
    editor.needsDisplay = true
    for button in [playToolbarButton, panel?.playButton].compactMap({ $0 }) {
      button.image = NSImage(
        systemSymbolName: state.action.symbol,
        accessibilityDescription: state.action.rawValue)
      button.setAccessibilityLabel(state.action.rawValue)
    }
    refreshStatus()
    if mustShowControls { restoreChrome() }
    // The window subtitle is operator-facing: a local-only build is simply "On This Mac".
    state.cloud = containerID.isEmpty ? "On This Mac" : script.cloudStatus.rawValue
    preview.reflection.viewport.driver?.authoritative = output == nil && floating == nil
    preview.reflection.viewport.driver?.update()
    output?.reflection.viewport.driver?.update()
    floating?.reflection.viewport.driver?.update()
    state.dockLive = cameraDock != nil
    let previousDestination = state.liveDestination
    state.liveDestination =
      output != nil
      ? output?.window?.screen?.localizedName ?? "Display"
      : cameraDock != nil
        ? "Camera Dock"
        : floating != nil ? "Floating Window" : nil
    if previousDestination != state.liveDestination,
      let menu = NSApp.mainMenu?.item(withTitle: "Present")?.submenu
    {
      menu.delegate?.menuNeedsUpdate?(menu)
    }
    updatePreviewCaption()
    floating?.window?.ignoresMouseEvents =
      cameraDock == nil && state.clickThrough && session.state == .running
    state.speed = min(
      state.maximum,
      session.state == .idle ? script.model.preferredSpeedLinesPerMinute : session.preferredLPM)
    window?.subtitle = state.cloud
    if let item = window?.toolbar?.items.first(where: { $0.itemIdentifier.rawValue == "present" }) {
      let live = output != nil || cameraDock != nil || floating != nil
      item.label =
        output != nil
        ? "Presenting · \(output?.window?.screen?.localizedName ?? Self.unnamedPresentSurface)"
        : cameraDock != nil
          ? "Presenting · Camera Dock"
          : floating != nil ? "Presenting · Floating" : "Present"
      if let button = item.view as? NSPopUpButton {
        let menu = presentationMenu()
        let title = NSMenuItem(title: item.label, action: nil, keyEquivalent: "")
        title.image = NSImage(systemSymbolName: "display", accessibilityDescription: nil)
        menu.insertItem(title, at: 0)
        button.menu = menu
        button.synchronizeTitleAndSelectedItem()
        // The output-mode chip takes the accent while live; the text carries the state too.
        button.contentTintColor = live ? .controlAccentColor : nil
      }
    }
    let toolbarButtons =
      window?.toolbar?.items.flatMap {
        ($0.view as? NSStackView)?.arrangedSubviews.compactMap { $0 as? ActionButton } ?? []
      } ?? []
    for button in toolbarButtons + (panel?.transportButtons ?? []) {
      if let command = button.playbackCommand {
        let help = CommandRouter.help(
          for: command, action: command == .toggle ? state.action.rawValue : nil)
        button.toolTip = help
        switch command {
        case .nextParagraph, .previousParagraph:
          button.isEnabled = !state.measuringPreview && !session.paragraphPositions.isEmpty
        case .restart, .reverse: button.isEnabled = !state.empty
        default: button.isEnabled = true
        }
        button.setAccessibilityHelp(help)
      }
    }
    updateReadout()
    updateEditorParagraph()
    updateProgressTimer()
    updateFloatingOptions()
    tourStorage?.stopIfBlocked()
    scheduleTransitionAnnouncement()
  }

  private func scheduleTransitionAnnouncement() {
    guard !controlsClosing, !announcementQueued, NSWorkspace.shared.isVoiceOverEnabled else {
      return
    }
    // Coalesce prepare, play and voice callbacks that occur in one turn.
    announcementQueued = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.announcementQueued = false
      let next = OperatorTransition(
        playback: self.session.state, action: self.session.transportAction,
        voice: self.state.voiceState,
        pendingRevision: self.session.pendingRevision, destination: self.state.liveDestination)
      let text = next.announcement(after: self.announcedTransition)
      self.announcedTransition = next
      guard let text, !self.controlsClosing else { return }
      let windows = [self.window, self.panel?.window, self.floating?.window, self.output?.window]
      OperatorAnnouncement.post(text, in: windows.compactMap { $0 }.first { $0.isKeyWindow })
    }
  }

  private func refreshStatus() {
    state.status = session.message + (script.notice.isEmpty ? "" : " · " + script.notice)
    if let notice = PresentationFont.notice(state.style) { state.status += " · " + notice }
    state.hasNotice =
      session.notice != nil || !script.notice.isEmpty || PresentationFont.notice(state.style) != nil
  }
  private func setPersistentStatus(_ message: String) {
    session.message = message
    refreshStatus()
  }
  func reflect() {
    if ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" {
      UserDefaults.standard.set(state.horizontal, forKey: "reflectHorizontal")
      UserDefaults.standard.set(state.vertical, forKey: "reflectVertical")
    }
    if floating?.isCameraDock == true {
      floating?.reflection.horizontal = false
      floating?.reflection.vertical = false
    } else {
      floating?.reflection.horizontal = state.horizontal
      floating?.reflection.vertical = state.vertical
      floating?.root?.needsLayout = true
    }
    output?.reflection.horizontal = state.horizontal
    output?.reflection.vertical = state.vertical
    // A calibrated preview shows what the live surface shows. Camera Dock never mirrors and
    // replaces the reading guide with its own emphasis, so the preview follows it.
    for container in [preview.reflection, output?.reflection, floating?.reflection].compactMap({
      $0
    }) {
      container.calibrationTarget.guideFraction = state.style.readingGuideFraction
      container.calibrationTarget.isHidden = !state.calibrating
    }
    let dockLive = floating?.isCameraDock == true
    preview.reflection.horizontal = state.calibrated && state.horizontal && !dockLive
    preview.reflection.vertical = state.calibrated && state.vertical && !dockLive
    preview.reflection.viewport.hidesReadingGuide =
      preview.showsEmptyState || (state.calibrated && dockLive)
    preview.reflection.viewport.updateReadingGuideVisibility()
    updatePreviewCaption()
  }

  private func updatePreviewCaption() {
    let mirrored = preview.reflection.horizontal || preview.reflection.vertical
    let screen = output?.window?.screen?.localizedName ?? floating?.window?.screen?.localizedName
    let destination =
      output != nil
      ? (screen ?? "Display")
      : cameraDock != nil ? "Camera Dock" : floating == nil ? nil : "Floating Window"
    let live = output?.reflection ?? floating?.reflection
    let liveMirror = live.map { $0.horizontal || $0.vertical }
    var caption = Self.previewCaption(
      screen: destination, size: session.logicalSize, mirrored: mirrored)
    if let liveMirror, liveMirror != mirrored {
      caption =
        "Preview · \(mirrored ? "Mirrored" : "Unmirrored") · Output \(liveMirror ? "mirrored" : "unmirrored")"
    }
    previewCaption.stringValue = caption
    var details = [caption]
    if let screen, screen != destination { details.append(screen) }
    if liveMirror != nil && liveMirror != mirrored, let destination {
      details.append(destination)
      details.append("\(Int(session.logicalSize.width)) × \(Int(session.logicalSize.height))")
    }
    details.append("Scaled to fit. Line breaks match the prompt.")
    previewCaption.toolTip = details.joined(separator: "\n")
    previewCaption.setAccessibilityHelp(previewCaption.toolTip)
  }
  static let unnamedPresentSurface = "Present"
  static let presentDisplayDisconnectedRetained =
    "Present display disconnected — position retained"
  static let presentingStoppedRetained = "Presenting stopped — position retained"
  static let presentDisplayDisconnectedChoose =
    "Present display disconnected — choose a display"
  static func previewCaption(screen: String?, size: CGSize, mirrored: Bool) -> String {
    let orientation = mirrored ? "Mirrored" : "Unmirrored"
    let title =
      screen.map { "Preview · \(orientation) · \($0)" } ?? "Local Preview · \(orientation)"
    return title + " · \(Int(size.width)) × \(Int(size.height))"
  }
  func loadLatest() {
    perform {
      let oldText = session.snapshot?.attributed.string
      // Load Latest is an explicit command: capture the current view, not an earlier intent.
      let anchor = authoritative.captureAnchor()
      try session.loadLatest(script)
      if oldText != session.snapshot?.attributed.string { clearRehearsalMark() }
      cancelPendingNavigation()
      pendingPlay = false
      pendingResume = false
      state.style = script.model.readingStyle
      if oldText == session.snapshot?.attributed.string, let anchor, let id = session.snapshot?.id {
        pendingAnchor = ReadingAnchor(
          snapshotID: id, utf16Offset: anchor.utf16Offset,
          intraLineFraction: anchor.intraLineFraction)
      }
      render()
      refresh()
    }
  }
  /// Nominal capacity of the chosen destination. Paragraph gaps and mixed
  /// font sizes in the script can reduce the number of full lines in view.
  var calibrationLineEstimate: Int {
    let advance = PresentationFont.lineAdvance(state.style)
    return Int(session.logicalSize.height / max(1, advance))
  }
  func calibration() {
    if state.calibrating {
      endCalibration()
      return
    }
    guard !state.running, !session.measuring, !session.voiceSessionActive, cameraDock == nil else {
      state.status = "Pause playback and stop Follow Voice or Camera Dock to check alignment."
      return
    }
    state.calibrating = true
    if session.state == .idle { calibrationPreviewSize = session.logicalSize }
    reflect()
    focusPreview()
  }
  func endCalibration() {
    guard state.calibrating else { return }
    state.calibrating = false
    if let size = calibrationPreviewSize {
      calibrationPreviewSize = nil
      output?.onClose = nil
      output?.close()
      output = nil
      PresentationCoordinator.shared.release(self)
      if session.logicalSize != size {
        session.logicalSize = size
        render()
      }
    }
    reflect()
    refresh()
  }
  static let presentOnOperatorScreenNotice =
    "This screen will be covered. Press Escape or choose Stop Presenting to return."
  func showOutput(confirm: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
    presentOnDisplay(state.selectedDisplay, confirm: confirm)
  }
  func presentOnDisplay(
    _ key: String, confirm: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }
  ) {
    if let output, String(output.displayID) == key { return }
    guard state.calibrating || canBeginTake() else { return }
    let displays = displayProvider()
    guard
      let display = displays.first(where: {
        $0.selectionKey == key
      })
    else {
      state.status = "Saved display not connected — choose a display"
      return
    }
    guard confirmOperatorScreen(display, confirm: confirm) else { return }
    // Confirmation can run a nested event loop during a display disconnect.
    guard
      let display = displayProvider().first(where: {
        $0.id == display.id && $0.preference == display.preference && $0.screen === display.screen
      })
    else {
      state.status = Self.presentDisplayDisconnectedChoose
      return
    }
    perform {
      if state.calibrating {
        try PresentationCoordinator.shared.claim(self)
      } else {
        try claimAndPrepare()
      }
      let next = OutputWindowController(display: display)
      let wasRunning = !session.voiceSessionActive && (session.state == .running || pendingResume)
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = wasRunning
      selectDisplay(display.selectionKey)
      output?.onClose = nil
      output?.close()
      cameraDockReturnSurface = nil
      state.cameraDockReady = false
      let dockWasLive = cameraDock != nil
      floating?.onClose = nil
      floating?.close()
      floating = nil
      // The Dock kept the inspector on its own display; the picker may now name another.
      if dockWasLive { refreshCameraDockPreferencesForTarget(displays: displays) }
      session.logicalSize = display.screen.frame.size
      output = next
      (next.window as? OutputWindow)?.operatorController = self
      next.reflection.viewport.driver = DisplayLinkDriver(
        viewport: next.reflection.viewport, session: session)
      next.reflection.viewport.driver?.authoritative = true
      next.reflection.viewport.driver?.onError = { [weak self] in self?.present($0) }
      next.onClose = { [weak self] in self?.outputClosed() }
      render()
      next.showWindow(nil)
      next.window?.orderFrontRegardless()
      window?.makeKeyAndOrderFront(nil)
      focusPreview()
      if ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" {
        UserDefaults.standard.set(
          try JSONEncoder().encode(display.preference), forKey: "displayPreference")
      }
      if state.calibrating { refresh() } else { showControls() }
    }
  }
  private func confirmOperatorScreen(
    _ display: DisplayDescriptor, confirm: (NSAlert) -> NSApplication.ModalResponse
  ) -> Bool {
    guard display.screen == window?.screen else { return true }
    let alert = NSAlert()
    alert.messageText = "Present on the operator screen?"
    alert.informativeText = Self.presentOnOperatorScreenNotice
    alert.addButton(withTitle: "Present")
    alert.addButton(withTitle: "Cancel")
    return confirm(alert) == .alertFirstButtonReturn
  }

  var returnFromDockTitle: String? {
    guard cameraDock != nil, let destination = cameraDockReturnSurface else { return nil }
    let name: String
    switch destination {
    case .preview: name = "Local Preview"
    case .floating: name = "Floating Window"
    case .output(_, let preference, _, _): name = preference?.name ?? "Previous Display"
    }
    return "Return to \(name)" + (destination.wasRunning ? " and Resume" : " Paused")
  }

  func hideOutput() {
    endCalibration()
    if cameraDock != nil {
      leaveCameraDock(
        for: .preview(
          cameraDockReturnSurface?.logicalSize ?? session.logicalSize, wasRunning: false))
      return
    }
    output?.close()
    floating?.close()
    floating = nil
    refresh()
  }

  @objc func returnFromCameraDock() {
    guard let dock = cameraDock, let destination = cameraDockReturnSurface else { return }
    if case .output(let key, let preference, let size, _) = destination {
      let fallback = CameraDockReturnSurface.preview(size, wasRunning: false)
      guard
        let display = displayProvider().first(where: {
          $0.selectionKey == key && $0.preference == preference
        })
      else {
        leaveCameraDock(for: fallback)
        setPersistentStatus(Self.presentDisplayDisconnectedRetained)
        return
      }
      guard confirmOperatorScreen(display, confirm: confirmPresentation), cameraDock === dock else {
        return
      }
      guard
        displayProvider().contains(where: {
          $0.id == display.id && $0.preference == preference && $0.screen === display.screen
        })
      else {
        leaveCameraDock(for: fallback)
        setPersistentStatus(Self.presentDisplayDisconnectedRetained)
        return
      }
    }
    leaveCameraDock(for: destination)
  }

  private func leaveCameraDock(for destination: CameraDockReturnSurface) {
    guard let cameraDock else { return }
    preservePreparationAnchor()
    cameraDockReturnSurface = nil
    cameraDock.onClose = nil
    cameraDock.close()
    floating = nil
    refreshCameraDockPreferencesForTarget()
    state.cameraDockReady = false
    perform {
      try session.pause()
      pendingPlay = false
      pendingResume = destination.wasRunning
    }
    switch destination {
    case .floating:
      showFloating()
    case .output(let displayKey, let preference, let size, _):
      // The explicit return already confirmed coverage of this exact display.
      if displayProvider().contains(where: {
        $0.selectionKey == displayKey && $0.preference == preference
      }) {
        presentOnDisplay(displayKey, confirm: { _ in .alertFirstButtonReturn })
      }
      if output == nil {
        pendingResume = false
        returnToPreview(size: size)
        setPersistentStatus(Self.presentDisplayDisconnectedRetained)
      }
    case .preview(let size, _):
      returnToPreview(size: size)
    }
  }
  private func returnToPreview(size: CGSize) {
    perform {
      let running = !session.voiceSessionActive && (session.state == .running || pendingResume)
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = running
      session.logicalSize = size
      render()
      refresh()
    }
  }
  func outputClosed() {
    output = nil
    endCalibration()
    perform { try session.pauseSafely(Self.presentingStoppedRetained) }
    refresh()
  }
  @objc func screensChanged() {
    handleScreenParametersChanged(displayProvider())
  }
  func handleScreenParametersChanged(_ displays: [DisplayDescriptor]) {
    let cameraDockWasDisconnected =
      cameraDock.map { dock in
        guard let id = dock.displayID else { return false }
        return !displays.contains { $0.id == id }
      } ?? false
    if let cameraDock, let displayUUID = cameraDock.displayUUID,
      let remapped = displays.first(where: {
        ($0.preference.uuid ?? $0.preference.name) == displayUUID
      })
    {
      cameraDock.displayID = remapped.id
    }
    handleAvailableDisplayIDs(displays.map(\.id))
    refreshScreens(displays)
    if cameraDockWasDisconnected {
      refreshStatus()
      render()
    }
    if let cameraDock,
      let display = displays.first(where: { $0.id == cameraDock.displayID }),
      !cameraDock.updateCameraDockPlacement(
        on: display, preferences: cameraDock.dockPreferences, style: session.style)
    {
      cameraDockPlacementUnavailable()
      render()
    }
  }
  func handleAvailableDisplayIDs(_ ids: [CGDirectDisplayID]) {
    if let cameraDock, let id = cameraDock.displayID, !ids.contains(id) {
      pendingAnchor = cameraDock.reflection.viewport.captureAnchor() ?? pendingAnchor
      let restoredSize = cameraDockReturnSurface?.logicalSize ?? session.logicalSize
      cameraDockReturnSurface = nil
      perform { try session.pauseSafely("Camera Dock display disconnected — position retained") }
      cameraDock.onClose = nil
      cameraDock.close()
      floating = nil
      refreshCameraDockPreferencesForTarget()
      session.logicalSize = restoredSize
      state.cameraDockReady = false
      refresh()
      state.status = "Camera Dock display disconnected — position retained"
      return
    }
    if let floating, let id = floating.displayID, !ids.contains(id) {
      perform { try session.pauseSafely("Floating display disconnected — position retained") }
      if let screen = window?.screen ?? NSScreen.main, let frame = floating.window?.frame {
        floating.window?.setFrame(FrameClamp.clamp(frame, to: screen.visibleFrame), display: true)
        floating.displayID = DisplayDescriptor.all().first { $0.screen == screen }?.id
        floatingResized()
      }
    }
    if let output, !ids.contains(output.displayID) {
      perform { try session.pauseSafely(Self.presentDisplayDisconnectedChoose) }
      hideOutput()
      state.status = Self.presentDisplayDisconnectedChoose
    }
  }
  func refreshScreens(_ suppliedDisplays: [DisplayDescriptor]? = nil) {
    let displays = suppliedDisplays ?? displayProvider()
    let preferences = displays.map(\.preference)
    let selectedPreference =
      displayPreferencesBySelectionKey[state.selectedDisplay] ?? disconnectedDisplayPreference
    if let selectedPreference {
      if let index = DisplayMatcher.match(selectedPreference, in: preferences) {
        state.selectedDisplay = displays[index].selectionKey
        disconnectedDisplayPreference = nil
        if state.status == "Selected display not connected — choose a display"
          || state.status == "Saved display not connected"
        {
          refreshStatus()
        }
      } else {
        state.status = "Selected display not connected — choose a display"
        state.selectedDisplay = "disconnected"
        disconnectedDisplayPreference = selectedPreference
      }
    } else if state.selectedDisplay.isEmpty,
      let data = UserDefaults.standard.data(forKey: "displayPreference")
    {
      do {
        let saved = try JSONDecoder().decode(DisplayPreference.self, from: data)
        if let index = DisplayMatcher.match(saved, in: preferences) {
          state.selectedDisplay = displays[index].selectionKey
        } else {
          state.status = "Saved display not connected"
          state.selectedDisplay = "disconnected"
          disconnectedDisplayPreference = saved
        }
      } catch let error as NSError {
        state.status = "Display preference could not be read (\(error.code)). Choose a display."
      }
    }
    if state.selectedDisplay.isEmpty { state.selectedDisplay = displays.first?.selectionKey ?? "" }
    state.displays = displays.map(\.selectionKey)
    displayPreferencesBySelectionKey = Dictionary(
      uniqueKeysWithValues: displays.map { ($0.selectionKey, $0.preference) })
    refreshCameraDockPreferencesForTarget(displays: displays)
  }
  func displayName(_ key: String) -> String {
    guard
      let d = displayProvider().first(where: {
        $0.selectionKey == key
      })
    else { return "Disconnected" }
    return d.preference.name + (d.screen == window?.screen ? " (operator screen)" : "")
  }
  func windowDidMiniaturize(_ notification: Notification) {
    if output == nil && floating == nil {
      perform { try session.pauseSafely("Local preview hidden — paused") }
    }
  }
  @objc func sleeping() {
    perform { try session.pauseSafely("Paused for sleep") }
  }
  @objc func accountChanged() {
    script.notice =
      "iCloud account changed or unavailable. Unsaved edits are kept; use Save a Copy for local recovery."
    refresh()
    Task { await script.refreshCloudStatus() }
  }
  @objc func documentChanged() {
    session.changed(script)
    if session.pendingRevision && pendingTimedDuration != nil {
      pendingTimedDuration = nil
      timerCreatedTake = false
      state.timingError = "The script changed. Load the new version or choose a time for this take."
    }
    if !replacingEditor {
      let source = script.source
      if !editor.attributedString().isEqual(to: source) {
        replacingEditor = true
        let selected = editor.selectedRange()
        editor.textStorage?.setAttributedString(source)
        let textLength = editor.string.utf16.count
        let location = min(selected.location, textLength)
        let length = min(selected.length, textLength - location)
        editor.setSelectedRange(NSRange(location: location, length: length))
        replacingEditor = false
      }
    }
    if session.state == .idle && !replacingEditor {
      if state.style != script.model.readingStyle || sample?.revision != script.revision {
        state.style = script.model.readingStyle
        session.style = script.model.readingStyle
        render()
      }
    } else if !replacingEditor, session.snapshot?.revision == script.revision {
      syncStyleAfterUndo()
    }
    refresh()
  }
  func textDidChange(_ notification: Notification) {
    guard !replacingEditor, session.state == .idle else { return }
    replacingEditor = true
    script.replaceSource(editor.attributedString(), registerUndo: false)
    replacingEditor = false
    scheduleEditorPreview()
  }
  private func scheduleEditorPreview() {
    clearRehearsalMark()
    if state.timingError != nil {
      state.timingError = nil
      session.clearPreviewNotice()
    }
    editor.decoration.needsDisplay = true
    session.clearPreview()
    // The editor and document are already current. Let a burst of typing settle
    // before preparing a long prompt. Play and Start Here use the latest source
    // immediately, even if the delayed preview hasn't run yet.
    let revision = script.revision
    let longScript = script.source.length >= 50_000
    if longScript {
      state.measuringPreview = !state.empty
      updateReadout()
    }
    let delay = longScript ? 0.16 : 0
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
      guard let self, !self.controlsClosing, self.session.state == .idle,
        self.script.revision == revision, self.sample?.revision != revision
      else { return }
      self.render()
      self.refresh()
    }
  }
  func openDrop(_ urls: [URL]) {
    Task { @MainActor [weak self] in
      var latest: OperatorWindowController?
      let failures = await ScriptDrop.open(urls) { url in
        if latest != nil, let live = PresentationCoordinator.shared.owner, live.state.running {
          // Opening a window can finish synchronously. Give the display link a
          // frame between windows, with a bound for hidden or blocked displays.
          let previous = live.session.lastPresentedTarget
          for _ in 0..<6 {
            guard live.state.running, live.session.lastPresentedTarget == previous else { break }
            try await Task.sleep(for: .milliseconds(10))
          }
        }
        let (document, _) = try await NSDocumentController.shared.openDocument(
          withContentsOf: url, display: true)
        latest = document.windowControllers.compactMap { $0 as? OperatorWindowController }.first
      }
      guard !failures.isEmpty, let owner = latest ?? self else { return }
      // A modal alert would take the keyboard away from a live take.
      owner.state.dropFailures.append(contentsOf: failures)
      OperatorAnnouncement.post(owner.state.dropSummary, in: owner.window)
    }
  }
  var containerID: String { AppDelegate.iCloudContainerIdentifier() }
  func saveICloud() {
    Task { [weak self] in
      guard let self else { return }
      let container: URL?
      do {
        container = try await DocumentStorageService.shared.container(identifier: containerID)
      } catch let error as NSError {
        present(error)
        return
      }
      guard let directory = container
      else {
        state.status =
          containerID.isEmpty
          ? "iCloud not configured. Use File → Save for On This Mac."
          : "iCloud unavailable. Unsaved edits are kept; save On This Mac."
        return
      }
      let panel = NSSavePanel()
      panel.directoryURL = directory
      panel.nameFieldStringValue = script.model.title + ".cueflow"
      guard panel.runModal() == .OK, let url = panel.url else { return }
      script.save(to: url, ofType: ScriptDocument.nativeType, for: .saveAsOperation) {
        [weak self] error in
        if let error { self?.present(error) }
        Task { await self?.script.refreshCloudStatus() }
      }
    }
  }
  func requestDownload() {
    guard let url = script.fileURL else { return }
    Task {
      do {
        try await DocumentStorageService.shared.download(url)
        state.cloud = "Downloading…"
        await script.refreshCloudStatus()
      } catch let error as NSError { present(error) }
    }
  }
  func windowWillClose(_ notification: Notification) {
    controlsClosing = true
    inspectorPopover?.close()
    renderGeneration += 1
    tourStorage?.end()
    progressTimer?.invalidate()
    progressTimer = nil
    stop()
    NotificationCenter.default.removeObserver(self)
    NSWorkspace.shared.notificationCenter.removeObserver(self)
  }
}

extension OperatorWindowController {
  func execute(_ command: PlaybackCommand) {
    recordInteraction()
    switch command {
    case .toggle: toggle()
    case .faster: adjustSpeed(state.fineStep)
    case .slower: adjustSpeed(-state.fineStep)
    case .jumpFaster: adjustSpeed(state.jumpStep)
    case .jumpSlower: adjustSpeed(-state.jumpStep)
    case .restart: restart()
    case .nextParagraph:
      guard !state.measuringPreview && !session.paragraphPositions.isEmpty else { return }
      cancelPendingNavigation()
      perform {
        try session.step(forward: true)
        applyCurrentPosition()
      }
    case .previousParagraph:
      guard !state.measuringPreview && !session.paragraphPositions.isEmpty else { return }
      cancelPendingNavigation()
      perform {
        try session.step(forward: false)
        applyCurrentPosition()
      }
    case .reverse:
      cancelPendingNavigation()
      perform {
        let canceled = pendingTimedDuration != nil
        pendingTimedDuration = nil
        state.timingError = nil
        try session.reverse()
        if canceled { session.message = "Timed Scrolling canceled by direction change" }
        refresh()
      }
    case .exit: hideOutput()
    case .cameraDock: showCameraDock()
    }
  }
  func showControls() {
    if panel == nil { panel = ControlPanelController(controller: self) }
    panel?.showMicrophoneStatus(state.voiceState.microphoneLabel != nil)
    panel?.placeSafely()
    refresh()
  }

  static let cameraDockExplainerSeenKey = "cameraDockShareAcknowledged"
  static let cameraDockExplainer =
    "Camera Dock is anchored to the top of the display. The prompt stays below the housing band. Turn off the notch island for a plain tray. The prompt may be visible in screen recordings and full-display shares. Camera Dock does not access the camera or microphone."
  static let cameraDockCaptureDisclosure =
    "This prompt may appear in full-screen shares and recordings."

  var cameraDockMenuTitle: String {
    cameraDockMenuTitle(for: displayProvider())
  }

  var selectedPresentationSurface: String {
    if output != nil { return "output" }
    if cameraDock != nil { return "cameraDock" }
    if floating != nil { return "floating" }
    return "preview"
  }

  func selectPresentationSurface(_ surface: String) {
    switch surface {
    case "preview": hideOutput()
    case "output": showOutput()
    case "floating": showFloating()
    case "cameraDock":
      if cameraDock == nil { showCameraDock() }
    default: break
    }
  }

  var cameraDockCameraMayBeElsewhere: Bool {
    guard let cameraDock, let displayID = cameraDock.displayID else { return false }
    let displays = displayProvider()
    guard let display = displays.first(where: { $0.id == displayID }) else { return false }
    return cameraMayBeElsewhere(on: display, among: displays)
  }

  private func cameraMayBeElsewhere(
    on display: DisplayDescriptor, among displays: [DisplayDescriptor]
  ) -> Bool {
    !display.isBuiltIn && displays.contains(where: \.isBuiltIn)
  }

  var cameraDockPlacementMap: CameraDockPlacementMap? {
    let displays = displayProvider()
    let display =
      cameraDock.flatMap { dock in
        displays.first(where: { $0.id == dock.displayID })
      } ?? cameraDockTarget(in: displays)
    guard let display else { return nil }
    let preferences = cameraDock?.dockPreferences ?? cameraDockPreferences(for: display)
    let style = session.state == .idle ? state.style : session.style
    guard
      let layout = FloatingPrompterWindowController.cameraDockLayout(
        display: display, preferences: preferences, style: style)
    else { return nil }
    return CameraDockGeometry.placementMap(
      for: layout, displayName: display.screen.localizedName,
      cameraMayBeElsewhere: cameraMayBeElsewhere(on: display, among: displays))
  }

  /// The Output inspector tab expands the placement preview while it is visible. The
  /// flag drives only the preview map, so switching tabs during a take must not
  /// re-render or re-measure the playback surfaces: a re-measure resets the timeline
  /// velocity to the nominal pace and would drop a Follow Voice catch-up.
  func setCameraDockPlacementPreviewExpanded(_ expanded: Bool) {
    guard state.cameraDockPlacementPreviewExpanded != expanded else { return }
    state.cameraDockPlacementPreviewExpanded = expanded
    updatePlacementMapPreview()
  }

  /// Placement-only changes (the Display picker, a closed-Dock preference edit, a live Dock
  /// nudge that keeps its viewport size) refresh this map and nothing else. `render()` is
  /// reserved for a real playback layout change: it re-measures, and the measurement
  /// callback's `session.updateLayout` resets a running take's velocity to the nominal pace.
  func updatePlacementMapPreview() {
    preview.placementMapView.map =
      cameraDock != nil || state.cameraDockPlacementPreviewExpanded
      ? cameraDockPlacementMap : nil
  }

  private func confirmCameraDock(on display: DisplayDescriptor) -> Bool {
    let ephemeral = ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] == "1"
    if cameraDockShareAcknowledged
      || (!ephemeral && UserDefaults.standard.bool(forKey: Self.cameraDockExplainerSeenKey))
    {
      return true
    }
    let alert = NSAlert()
    alert.messageText = "Open Camera Dock on \(display.preference.name)?"
    alert.informativeText =
      Self.cameraDockCaptureDisclosure
      + "\n\nRehearse in Local Preview to keep the prompt in this window. Camera Dock opens paused and doesn’t use the camera or microphone."
    alert.addButton(withTitle: "Open Camera Dock")
    alert.addButton(withTitle: "Cancel")
    return confirmPresentation(alert) == .alertFirstButtonReturn
  }
  func showCameraDock() {
    guard cameraDock == nil, canBeginTake() else { return }
    perform {
      let displays = displayProvider()
      guard let display = cameraDockTarget(in: displays) else {
        setPersistentStatus("No display is available for Camera Dock. Connect or select a display.")
        return
      }
      let preferences = cameraDockPreferences(for: display)
      guard
        let next = FloatingPrompterWindowController(
          cameraDockOn: display, controller: self, preferences: preferences)
      else {
        setPersistentStatus(
          "Camera Dock does not fit this display. Choose a larger display or reduce text size."
        )
        return
      }

      guard confirmCameraDock(on: display) else { return }
      guard let current = cameraDockTarget(in: displayProvider()),
        current.id == display.id, current.preference == display.preference,
        current.screen === display.screen,
        current.cameraDockParameters == display.cameraDockParameters
      else {
        setPersistentStatus("The display changed. Choose a display and open Camera Dock again.")
        return
      }
      try claimAndPrepare()
      state.cameraDockWidth = preferences.width
      state.cameraDockLineCount = preferences.lineCount
      state.cameraDockHorizontalNudge = preferences.horizontalNudge
      state.cameraDockNotchIsland = preferences.notchIslandEnabled

      let running = !session.voiceSessionActive && (session.state == .running || pendingResume)
      // Return to the display Output is on. The picker may already name the next
      // destination, which Output has not moved to and the operator has not confirmed.
      let previous: CameraDockReturnSurface =
        if let output {
          .output(
            String(output.displayID), displays.first { $0.id == output.displayID }?.preference,
            session.logicalSize, wasRunning: running)
        } else if floating != nil {
          .floating(session.logicalSize, wasRunning: running)
        } else {
          .preview(session.logicalSize, wasRunning: running)
        }
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = false
      output?.onClose = nil
      output?.close()
      output = nil
      floating?.onClose = nil
      floating?.close()
      floating = next
      cameraDockReturnSurface = previous
      state.cameraDockReady = true
      cameraDockShareAcknowledged = true
      if ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" {
        UserDefaults.standard.set(true, forKey: Self.cameraDockExplainerSeenKey)
      }
      session.logicalSize = next.viewportSize
      next.reflection.viewport.driver = DisplayLinkDriver(
        viewport: next.reflection.viewport, session: session)
      next.reflection.viewport.driver?.authoritative = true
      next.reflection.viewport.driver?.onError = { [weak self] in self?.present($0) }
      next.onClose = { [weak self] in
        guard let self else { return }
        self.pendingAnchor =
          self.cameraDock?.reflection.viewport.captureAnchor()
          ?? self.pendingAnchor
        let restoredSize = self.cameraDockReturnSurface?.logicalSize ?? self.session.logicalSize
        self.cameraDockReturnSurface = nil
        self.perform { try self.session.pauseSafely("Camera Dock stopped — position retained") }
        self.floating = nil
        self.refreshCameraDockPreferencesForTarget()
        self.session.logicalSize = restoredSize
        self.state.cameraDockReady = false
        self.render()
        self.refresh()
      }
      render()
      next.showWindow(nil)
      showControls()
      refresh()
    }
  }

  @objc func cameraDockAction() { showCameraDock() }

  func showFloating() {
    guard let screen = window?.screen ?? NSScreen.main, canBeginTake() else { return }
    if floating != nil, cameraDock == nil { return }
    perform {
      try claimAndPrepare()
      let next = FloatingPrompterWindowController(screen: screen, controller: self)
      cameraDockReturnSurface = nil
      state.cameraDockReady = false
      let running = !session.voiceSessionActive && (session.state == .running || pendingResume)
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = running
      output?.onClose = nil
      output?.close()
      output = nil
      let dockWasLive = cameraDock != nil
      floating?.onClose = nil
      floating?.close()
      floating = nil
      // The Dock kept the inspector on its own display; the picker may now name another.
      if dockWasLive { refreshCameraDockPreferencesForTarget() }
      floating = next
      session.logicalSize = next.window?.contentView?.bounds.size ?? CGSize(width: 800, height: 400)
      next.reflection.viewport.driver = DisplayLinkDriver(
        viewport: next.reflection.viewport, session: session)
      next.reflection.viewport.driver?.authoritative = true
      next.reflection.viewport.driver?.onError = { [weak self] in self?.present($0) }
      next.onClose = { [weak self] in
        guard let self else { return }
        self.perform { try self.session.pauseSafely("Floating prompter stopped") }
        self.floating = nil
        self.refresh()
      }
      render()
      next.showWindow(nil)
      showControls()
      refresh()
    }
  }
  private func preservePreparationAnchor() {
    if pendingAnchor == nil { pendingAnchor = authoritative.captureAnchor() }
  }
  func cancelPendingNavigation() {
    previewStartOffset = nil
    pendingAnchor = nil
  }
  func scrub(delta: Double, momentum: Bool) {
    if !momentum { cancelPendingNavigation() }
    perform {
      try session.scrub(delta: delta, momentum: momentum)
      applyCurrentPosition()
    }
  }
  func seek(_ position: Double) {
    cancelPendingNavigation()
    perform {
      try session.seek(position)
      applyCurrentPosition()
    }
  }
  func resumeAfterMeasurement() {
    guard !session.voiceSessionActive else {
      pendingResume = false
      return
    }
    if session.measuring {
      pendingResume = true
    } else {
      perform {
        let saved = session.countdownSeconds
        session.countdownSeconds = 0
        defer { session.countdownSeconds = saved }
        try session.toggle(script)
      }
    }
  }
  func floatingResized() {
    guard let floating, let size = floating.window?.contentView?.bounds.size else { return }
    perform {
      let running = !session.voiceSessionActive && (session.state == .running || pendingResume)
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = running
      session.logicalSize = size
      render()
    }
  }
  func updateFloatingOptions() {
    floating?.root?.updateFloatingGrip()
    if cameraDock == nil {
      floating?.window?.backgroundColor = NSColor.black.withAlphaComponent(
        state.clickThrough && session.state == .running ? 0 : 0.02)
    }
    floating?.window?.alphaValue =
      cameraDock != nil
      ? 1 : min(1, max(0.3, state.floatingOpacity))
    floating?.window?.collectionBehavior =
      cameraDock != nil
      ? [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]
      : state.overFullScreen ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
    updatePromptContrast()
  }

  func toggleHighContrast() {
    state.highContrastText.toggle()
    updatePromptContrast()
    restoreChrome()
    OperatorAnnouncement.post(
      state.highContrastText ? "High-contrast text on" : "Prompt colors restored", in: window)
  }

  private func updatePromptContrast() {
    let enabled = state.highContrastText
    var ratio = preview.reflection.viewport.updateContrast(highContrast: enabled, backing: .opaque)
    if let output {
      ratio = min(
        ratio, output.reflection.viewport.updateContrast(highContrast: enabled, backing: .opaque))
    }
    if let floating {
      let backing: PrompterViewport.Backing =
        cameraDock == nil
        ? .floating(alpha: state.floatingOpacity) : .dock
      ratio = min(
        ratio, floating.reflection.viewport.updateContrast(highContrast: enabled, backing: backing))
    }
    let warning: String
    if ratio < 4.5 && !state.empty {
      let low = String(format: "Low contrast (%.1f:1).", ratio)
      if enabled && floating != nil {
        warning =
          low
          + (cameraDock == nil
            ? " Increase window or text background opacity."
            : " Increase text background opacity.")
      } else {
        warning = low + (enabled ? " Adjust the background." : "")
      }
    } else {
      warning = ""
    }
    if state.contrastWarning != warning { state.contrastWarning = warning }
  }

  func cameraDockResized(to size: CGSize) {
    guard cameraDock != nil else { return }
    perform {
      let running = !session.voiceSessionActive && (session.state == .running || pendingResume)
      try session.pause()
      preservePreparationAnchor()
      pendingPlay = false
      pendingResume = running
      session.logicalSize = size
      render()
    }
  }

  func displayDescriptor(on screen: NSScreen) -> DisplayDescriptor? {
    displayProvider().first { $0.screen == screen }
  }

  func cameraDockMenuTitle(for displays: [DisplayDescriptor]) -> String {
    if cameraDock?.dockLocation == .camera { return "Camera Dock" }
    guard let display = cameraDockTarget(in: displays) else { return "Camera Dock" }
    return CameraDockDisplaySelection.menuTitle(
      isBuiltIn: display.isBuiltIn && !display.isMirrored,
      isMirrored: display.isMirrored,
      safeTop: CameraDockGeometry.cameraSafeAreaHeight(on: display.cameraDockParameters),
      islandEnabled: cameraDockPreferences(for: display).notchIslandEnabled)
  }

  func cameraDockTarget(in displays: [DisplayDescriptor]) -> DisplayDescriptor? {
    let candidates = displays.map {
      CameraDockDisplayCandidate(
        id: $0.selectionKey, isBuiltIn: $0.isBuiltIn, isMirrored: $0.isMirrored)
    }
    guard
      let id = CameraDockDisplaySelection.preferred(
        in: candidates, selectedID: state.selectedDisplay)
    else { return nil }
    return displays.first { $0.selectionKey == id }
  }

  /// The Display picker. The Camera Dock inspector values follow the new target at once,
  /// so an edit made on the newly chosen display persists that display's own width and
  /// line count rather than the previous display's.
  func selectDisplay(_ key: String) {
    guard state.selectedDisplay != key else { return }
    state.selectedDisplay = key
    refreshCameraDockPreferencesForTarget()
    updatePlacementMapPreview()
  }

  private func cameraDockPreferences(for display: DisplayDescriptor) -> CameraDockPreferences {
    cameraDockPreferenceCatalog.preference(
      forDisplayUUID: display.preference.uuid ?? display.preference.name,
      screenWidth: Double(display.screen.frame.width))
  }

  private func refreshCameraDockPreferencesForTarget(
    displays suppliedDisplays: [DisplayDescriptor]? = nil
  ) {
    let displays = suppliedDisplays ?? displayProvider()
    guard cameraDock == nil else { return }
    guard let display = cameraDockTarget(in: displays) else {
      state.cameraDockWidth = CameraDockGeometry.minimumWidth
      state.cameraDockLineCount = CameraDockGeometry.defaultLineCount
      state.cameraDockHorizontalNudge = 0
      return
    }
    let preference = cameraDockPreferences(for: display)
    state.cameraDockWidth = preference.width
    state.cameraDockLineCount = preference.lineCount
    state.cameraDockHorizontalNudge = preference.horizontalNudge
    state.cameraDockNotchIsland = preference.notchIslandEnabled
  }

  private var cameraDockIslandPreference: Bool? { state.cameraDockNotchIsland ? nil : false }

  private func persistCameraDockPreferences(
    _ preference: CameraDockPreferences, for display: DisplayDescriptor
  ) {
    cameraDockPreferenceCatalog.set(
      preference, forDisplayUUID: display.preference.uuid ?? display.preference.name)
    guard ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" else { return }
    perform {
      UserDefaults.standard.set(
        try JSONEncoder().encode(cameraDockPreferenceCatalog), forKey: "cameraDockPreferences")
    }
  }

  private func setCameraDockPreference(_ preference: CameraDockPreferences) {
    let normalized = preference.normalized()
    state.cameraDockWidth = normalized.width
    state.cameraDockLineCount = normalized.lineCount
    state.cameraDockHorizontalNudge = normalized.horizontalNudge
    state.cameraDockNotchIsland = normalized.notchIslandEnabled
    let displays = displayProvider()
    let display =
      cameraDock.flatMap { dock in displays.first { $0.id == dock.displayID } }
      ?? cameraDockTarget(in: displays)
    guard let display else { return }
    persistCameraDockPreferences(normalized, for: display)
    if let cameraDock {
      guard
        cameraDock.updateCameraDockPlacement(
          on: display, preferences: normalized, style: session.style)
      else {
        cameraDockPlacementUnavailable()
        render()
        return
      }
    } else {
      updatePlacementMapPreview()
    }
  }

  func setCameraDockWidth(_ width: Double) {
    setCameraDockPreference(
      CameraDockPreferences(
        width: width, lineCount: state.cameraDockLineCount,
        horizontalNudge: state.cameraDockHorizontalNudge,
        forceNotchAttachment: cameraDockIslandPreference))
  }

  /// Draws the island around an emulated housing on displays without a notch, or the
  /// plain tray below the menu bar when off. Displays with a notch always attach.
  func setCameraDockNotchIsland(_ enabled: Bool) {
    setCameraDockPreference(
      CameraDockPreferences(
        width: state.cameraDockWidth, lineCount: state.cameraDockLineCount,
        horizontalNudge: state.cameraDockHorizontalNudge,
        forceNotchAttachment: enabled ? nil : false))
  }

  func setCameraDockLineCount(_ lineCount: Int) {
    setCameraDockPreference(
      CameraDockPreferences(
        width: state.cameraDockWidth, lineCount: lineCount,
        horizontalNudge: state.cameraDockHorizontalNudge,
        forceNotchAttachment: cameraDockIslandPreference))
  }

  func setCameraDockHorizontalNudge(_ nudge: Double) {
    setCameraDockPreference(
      CameraDockPreferences(
        width: state.cameraDockWidth, lineCount: state.cameraDockLineCount,
        horizontalNudge: nudge, forceNotchAttachment: cameraDockIslandPreference))
  }

  func resetCameraDockPreferences() {
    guard
      let display = cameraDock.flatMap({ dock in
        displayProvider().first { $0.id == dock.displayID }
      }) ?? cameraDockTarget(in: displayProvider())
    else { return }
    setCameraDockPreference(.defaults(screenWidth: Double(display.screen.frame.width)))
  }

  private func cameraDockPlacementUnavailable() {
    guard let cameraDock else { return }
    pendingAnchor = cameraDock.reflection.viewport.captureAnchor() ?? pendingAnchor
    let restoredSize = cameraDockReturnSurface?.logicalSize ?? session.logicalSize
    cameraDockReturnSurface = nil
    let message =
      "Camera Dock unavailable — position retained. Choose a larger display or reduce text size."
    perform { try session.pauseSafely(message) }
    cameraDock.onClose = nil
    cameraDock.close()
    floating = nil
    refreshCameraDockPreferencesForTarget()
    session.logicalSize = restoredSize
    state.cameraDockReady = false
    refresh()
    setPersistentStatus(message)
  }
  func updateReadout() {
    let measuring = state.measuringPreview || session.measuring
    var next = TakeReadout.Values()
    next.elapsed = TakeReadout.seconds(session.elapsedSeconds)
    if !measuring && !state.empty {
      next.remaining = session.remainingSeconds.map { TakeReadout.seconds(ceil($0 - 0.000_001)) }
    }
    next.playing = session.state == .running
    next.active = session.state != .idle
    if measuring {
      next.status = "Measuring…"
    } else {
      switch session.state {
      case .countingDown: next.status = "Starting · \(session.countdownDigit ?? 0)"
      case .running: next.status = "Playing"
      case .idle: next.status = state.empty ? "Empty" : "Ready"
      case .paused:
        switch session.transportAction {
        case .restart: next.status = "End of script"
        case .playForward: next.status = "Start of script"
        default: next.status = "Paused"
        }
      }
    }
    if session.timeline.direction == .reverse {
      next.status += " · Reverse"
    } else if session.timedDuration != nil {
      next.status += " · Timed"
    }
    let pace = state.empty || measuring ? state.speed : session.effectiveLPM
    next.effectivePace = pace
    next.paceLimited =
      !session.voiceSessionActive && !state.empty && !measuring
      && abs(pace - session.preferredLPM) > 0.05
    if session.lines > 0 && !session.voiceSessionActive && !measuring {
      next.estimatedWPM = pace * Double(session.words) / Double(session.lines)
    }
    if !measuring, let end = session.timeline.upperBound, end > 0 {
      perform {
        let position = try session.position(at: session.effectiveTime)
        next.progress = min(1, max(0, position / end))
      }
    }
    readout.update(next)
  }
  func updateProgressTimer() {
    let active = session.state == .running || session.state == .countingDown
    if active, progressTimer == nil {
      progressTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.progressTick() }
      }
      if let progressTimer { RunLoop.main.add(progressTimer, forMode: .common) }
    }
    if !active {
      progressTimer?.invalidate()
      progressTimer = nil
      restoreChrome()
    }
  }
  func progressTick() {
    updateReadout()
    updateEditorParagraph()
    let point = NSEvent.mouseLocation
    let overApp = [window, output?.window, floating?.window, panel?.window].compactMap { $0 }
      .contains { $0.isVisible && $0.frame.contains(point) }
    if overApp, point != lastPointer {
      lastPointerTime = session.clock()
      restoreChrome()
    }
    lastPointer = point
    if mustShowControls || session.clock() - lastPointerTime < 2 {
      restoreChrome()
    } else {
      setSecondaryControlsHidden(true)
    }
  }

  private var mustShowControls: Bool {
    !state.hideControls || session.state != .running || state.pending || state.hasNotice
      || state.voiceState.microphoneLabel != nil || state.calibrating
      || !state.contrastWarning.isEmpty || state.timingError != nil
      || (window?.isKeyWindow == true && window?.firstResponder !== preview
        && window?.firstResponder !== window)
  }

  func recordInteraction() {
    lastPointerTime = session.clock()
    restoreChrome()
  }

  private func setSecondaryControlsHidden(_ hidden: Bool) {
    guard state.secondaryControlsHidden != hidden else { return }
    state.secondaryControlsHidden = hidden
    // Keep Pause, Present, the explicit Controls panel and every notice usable. Changing
    // toolbar visibility changes the content geometry and can move the prompt on screen.
    let transport = window?.toolbar?.items.first { $0.itemIdentifier.rawValue == "transport" }
    for case let button as ActionButton in (transport?.view as? NSStackView)?.arrangedSubviews ?? []
    where button.playbackCommand != .toggle {
      button.alphaValue = hidden ? 0 : 1
    }
  }
  func restoreChrome() { setSecondaryControlsHidden(false) }
  @objc func editorUndoChanged(_ notification: Notification) {
    script.updateChangeCount(
      notification.name == .NSUndoManagerDidUndoChange ? .changeUndone : .changeRedone)
    guard !replacingEditor else { return }
    if session.state == .idle, !editor.attributedString().isEqual(to: script.source) {
      replacingEditor = true
      script.replaceSource(editor.attributedString(), registerUndo: false)
      replacingEditor = false
      scheduleEditorPreview()
    }
    let speed = script.model.preferredSpeedLinesPerMinute
    if speed != state.speed {
      perform {
        try session.speed(speed)
        state.speed = session.preferredLPM
        refresh()
      }
    }
    if session.state == .idle || session.snapshot?.revision == script.revision {
      syncStyleAfterUndo()
    }
  }
  @objc func editorUndoGroupClosed(_ notification: Notification) {
    guard let undoManager = notification.object as? UndoManager else { return }
    guard
      undoManager.groupingLevel == 0, !undoManager.isUndoing, !undoManager.isRedoing
    else { return }
    script.updateChangeCount(.changeDone)
  }
  var isInspectorVisible: Bool {
    inspectorItem?.isCollapsed == false || inspectorPopover?.isShown == true
  }
  @objc func toggleFocusMode() {
    guard !controlsClosing, isFocusMode || !state.empty else { return }
    inspectorPopover?.close()
    tourStorage?.end()
    isFocusMode.toggle()
    focusStopButton.isHidden = !isFocusMode || !state.active
    focusButton.title = isFocusMode ? "Exit Focus Mode" : "Focus Mode"
    focusButton.toolTip =
      isFocusMode
      ? "Bring the script and inspector back. Escape also exits when no output is live."
      : "Enlarge the preview by hiding the script and inspector."
    balancePanes()
    focusPreview()
  }

  @objc func toggleInspector() {
    guard let window, let content = window.contentView else { return }
    if let inspectorPopover, inspectorPopover.isShown {
      inspectorPopover.close()
      return
    }
    if !canFitInspector {
      let anchor = window.toolbar?.items.first { $0.itemIdentifier.rawValue == "inspector" }?.view
      let popover = NSPopover()
      popover.behavior = .transient
      let available = window.screen?.visibleFrame.height ?? 700
      popover.contentSize = CGSize(width: 310, height: min(640, available - 90))
      popover.contentViewController = NSHostingController(
        rootView: OperatorControls(state: state, controller: self))
      inspectorPopover = popover
      if let anchor, anchor.window === window {
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
      } else {
        let rect = CGRect(
          x: content.bounds.maxX - 32, y: content.bounds.midY, width: 24, height: 24)
        popover.show(relativeTo: rect, of: content, preferredEdge: .minX)
      }
      return
    }
    userCollapsedInspector = inspectorItem?.isCollapsed == false
    OperatorPreferences.store(userCollapsedInspector, key: "inspectorCollapsed")
    balancePanes()
  }

  func balancePanes() {
    guard !controlsClosing, !balancing, let window, let inspectorItem,
      let editorItem = splitController.splitViewItems.first
    else { return }
    balancing = true
    defer { balancing = false }
    let width = window.contentLayoutRect.width
    let showInspector = canFitInspector && !userCollapsedInspector
    if canFitInspector, inspectorPopover?.isShown == true { inspectorPopover?.close() }
    if !showInspector { inspectorWidthConstraint?.isActive = false }
    if isFocusMode { editorWidthConstraint?.isActive = false }
    if editorItem.isCollapsed != isFocusMode { editorItem.isCollapsed = isFocusMode }
    if inspectorItem.isCollapsed == showInspector { inspectorItem.isCollapsed = !showInspector }
    let editorWidth =
      width < Self.inspectorMinimumWidth
      ? (width * 0.34).rounded() : (showInspector ? width - 830 : 420)
    editorWidthConstraint?.constant = min(420, max(320, editorWidth))
    editorWidthConstraint?.isActive = !isFocusMode
    inspectorWidthConstraint?.isActive = showInspector
    window.contentView?.layoutSubtreeIfNeeded()
  }

  func trySample() {
    guard script.source.length == 0, session.state == .idle else { return }
    editor.insertText(
      ScriptDocument.plainText(ScriptDocument.sampleText),
      replacementRange: NSRange(location: 0, length: 0))
    editor.setSelectedRange(NSRange(location: 0, length: 0))
    editor.scrollToBeginningOfDocument(nil)
    window?.makeFirstResponder(editor)
  }
  @objc func findInScript(_ sender: NSMenuItem) {
    if isFocusMode { toggleFocusMode() }
    window?.makeFirstResponder(editor)
    editor.performTextFinderAction(sender)
  }
  @objc func startHere() {
    guard session.state == .idle, canBeginTake() else { return }
    if sample?.revision != script.revision { render() }
    let string = script.source.string
    let caret = min(editor.selectedRange().location, max(0, script.source.length - 1))
    rehearsalMark = GraphemeBoundary.alignDown(caret, in: string)
    state.hasRehearsalMark = true
    returnToMark()
  }
  @objc func returnToMark() {
    guard let rehearsalMark, let id = session.snapshot?.id ?? sample?.id else { return }
    if state.measuringPreview {
      previewStartOffset = rehearsalMark
    } else if session.measuring {
      pendingAnchor = ReadingAnchor(snapshotID: id, utf16Offset: rehearsalMark)
    } else if let position = authoritative.restore(
      ReadingAnchor(snapshotID: id, utf16Offset: rehearsalMark))
    {
      if session.state != .idle { takeManualControl("Return to rehearsal mark") }
      seek(position)
      updateEditorParagraph()
    }
    focusPreview()
  }
  private func clearRehearsalMark() {
    rehearsalMark = nil
    previewStartOffset = nil
    state.hasRehearsalMark = false
  }
  @objc private func editorDidScroll() {
    if state.active { state.browsingScript = true }
  }
  @objc func returnToCurrentLine() {
    guard state.active, !session.pendingRevision else { return }
    if isFocusMode { toggleFocusMode() }
    state.browsingScript = false
    if let offset = authoritative.captureAnchor()?.utf16Offset {
      editor.scrollRangeToVisible(
        NSRange(location: min(offset, editor.string.utf16.count), length: 0))
    }
  }

  func updateEditorParagraph() {
    let offset =
      session.state == .idle || session.pendingRevision
      ? nil : authoritative.captureAnchor()?.utf16Offset
    if editor.currentTakeOffset != offset {
      editor.currentTakeOffset = offset
      if let offset, !state.browsingScript {
        editor.scrollRangeToVisible(
          NSRange(location: min(offset, editor.string.utf16.count), length: 0))
      }
      editor.needsDisplay = true
    }
  }
  func windowDidResize(_ notification: Notification) {
    balancePanes()
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [
      .init("transport"), .init("present"), .init("inspector"), .init("editorSeparator"),
      .init("inspectorSeparator"),
      .flexibleSpace,
    ]
  }
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [
      .init("editorSeparator"), .flexibleSpace, .init("transport"), .flexibleSpace,
      .init("present"),
      .init("inspectorSeparator"), .init("inspector"),
    ]
  }
  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    if id.rawValue == "editorSeparator" {
      return NSTrackingSeparatorToolbarItem(
        identifier: id, splitView: splitController.splitView, dividerIndex: 0)
    }
    if id.rawValue == "inspectorSeparator" {
      return NSTrackingSeparatorToolbarItem(
        identifier: id, splitView: splitController.splitView, dividerIndex: 1)
    }
    if id.rawValue == "transport" {
      let item = NSToolbarItemGroup(itemIdentifier: id)
      item.label = "Playback"
      let row = NSStackView()
      row.spacing = 6
      for command in PlaybackCommand.transportButtons {
        let button = ActionButton(symbol: command.symbol, label: command.title) { [weak self] in
          self?.execute(command)
        }
        button.playbackCommand = command
        button.widthAnchor.constraint(equalToConstant: command == .toggle ? 42 : 28).isActive = true
        if command == .toggle {
          playToolbarButton = button
          button.bezelStyle = .circular
          button.wantsLayer = true
          button.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
          button.layer?.cornerRadius = 12
          button.bezelColor = .controlAccentColor
          button.contentTintColor = .white
        }
        row.addArrangedSubview(button)
      }
      item.view = row
      return item
    }
    if id.rawValue == "present" {
      // A plain item keeps the custom pull-down; NSMenuToolbarItem drops a custom view, so the
      // live "Presenting · …" chip would never reach the screen.
      let item = NSToolbarItem(itemIdentifier: id)
      item.label = "Present"
      item.image = NSImage(systemSymbolName: "display", accessibilityDescription: "Present")
      let button = NSPopUpButton(frame: .zero, pullsDown: true)
      let menu = presentationMenu()
      let title = NSMenuItem(title: "Present", action: nil, keyEquivalent: "")
      title.image = NSImage(systemSymbolName: "display", accessibilityDescription: nil)
      menu.insertItem(title, at: 0)
      button.menu = menu
      button.bezelStyle = .texturedRounded
      button.setAccessibilityLabel("Present")
      item.view = button
      return item
    }
    let item = NSToolbarItem(itemIdentifier: id)
    item.label = "Inspector"
    item.view = ActionButton(symbol: "sidebar.right", label: "Toggle Inspector · ⌃⌘I") {
      [weak self] in self?.toggleInspector()
    }
    return item
  }
  func presentationMenu() -> NSMenu {
    let menu = NSMenu(title: "Present")
    Self.populatePresentationMenu(menu, for: self)
    return menu
  }

  /// The menu bar resolves the current script at invocation. Each toolbar belongs
  /// to its own script, even if another document currently has keyboard focus.
  static func populatePresentationMenu(
    _ menu: NSMenu, for controller: OperatorWindowController?, delegate: AppDelegate? = nil
  ) {
    // Menu-bar equivalents also run while menus are closed. AppKit validates them
    // against the current owner on each update. A toolbar already knows its owner.
    menu.autoenablesItems = delegate != nil
    menu.removeAllItems()
    let displays = controller?.displayProvider() ?? []
    let canStart =
      controller?.session.snapshot != nil || controller?.script.hasReadableSource == true
    let target: AnyObject? = delegate ?? (controller as AnyObject?)
    let onDisplay = NSMenuItem(title: "On Display", action: nil, keyEquivalent: "")
    let displayMenu = NSMenu(title: "On Display")
    displayMenu.autoenablesItems = false
    for display in displays {
      let item = NSMenuItem(
        title: controller?.displayName(display.selectionKey) ?? display.preference.name,
        action: #selector(presentOnDisplay(_:)), keyEquivalent: "")
      item.representedObject = display.selectionKey
      item.target = target
      item.state = controller?.output?.displayID == display.id ? .on : .off
      item.isEnabled = item.state != .on && (canStart || controller?.state.calibrating == true)
      displayMenu.addItem(item)
    }
    onDisplay.submenu = displayMenu
    onDisplay.isEnabled = !displays.isEmpty && (canStart || controller?.state.calibrating == true)
    menu.addItem(onDisplay)
    let floating = NSMenuItem(
      title: "Floating Window", action: #selector(floatingAction), keyEquivalent: "")
    floating.target = target
    floating.state = controller?.selectedPresentationSurface == "floating" ? .on : .off
    floating.isEnabled = canStart && floating.state != .on
    menu.addItem(floating)
    let dock = NSMenuItem(
      title: "Camera Dock", action: #selector(cameraDockAction), keyEquivalent: "")
    dock.target = target
    dock.state = controller?.cameraDock == nil ? .off : .on
    dock.isEnabled = canStart && dock.state != .on && !displays.isEmpty
    if delegate != nil {
      CommandRouter.applyShortcut(
        CommandRouter.map.shortcuts(for: .cameraDock).first { $0.command }, to: dock)
    }
    menu.addItem(dock)
    menu.addItem(.separator())
    if let title = controller?.returnFromDockTitle {
      let item = NSMenuItem(
        title: title, action: #selector(returnFromCameraDock), keyEquivalent: "")
      item.target = target
      menu.addItem(item)
    }
    let stop = NSMenuItem(
      title: "Stop Presenting", action: #selector(stopPresenting), keyEquivalent: "")
    stop.target = target
    stop.isEnabled = controller?.output != nil || controller?.floating != nil
    stop.toolTip = "Return to a paused Local Preview (Escape)"
    menu.addItem(stop)
  }
  @objc func presentOnDisplay(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    presentOnDisplay(key, confirm: confirmPresentation)
  }
  @objc func floatingAction() { showFloating() }
  @objc func stopPresenting() { hideOutput() }
  @objc func controlsAction() { showControls() }
  @objc func saveCloudAction() { saveICloud() }
  @objc func downloadAction() { requestDownload() }
  @objc func refreshCloudAction() { Task { await script.refreshCloudStatus() } }
  @objc func stopTakeAction() { stop() }
}
