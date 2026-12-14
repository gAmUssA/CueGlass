import AppKit
import CueFlowCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate,
  NSMenuItemValidation
{
  var documents: CueFlowDocumentController?
  private var hasCloudCommands = false
  private weak var presentationMenu: NSMenu?
  private(set) var settings: SettingsWindowController?
  func applicationWillFinishLaunching(_ notification: Notification) {
    #if DEBUG
      // Set diagnostic appearance before AppKit can create an untitled document.
      if ProcessInfo.processInfo.environment["CUEGLASS_VISUAL_CHECK"] == "1" {
        let dark = ProcessInfo.processInfo.environment["CUEGLASS_VISUAL_APPEARANCE"] == "dark"
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      }
    #endif
    documents = CueFlowDocumentController()
    buildMenu()
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    #if DEBUG
      let visualCheck = ProcessInfo.processInfo.environment["CUEGLASS_VISUAL_CHECK"] == "1"
    #else
      let visualCheck = false
    #endif
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
      || (ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] == "1"
        && !visualCheck)
    {
      return
    }
    NSApp.activate(ignoringOtherApps: true)
    if NSDocumentController.shared.documents.isEmpty {
      NSDocumentController.shared.newDocument(nil)
    }
    DispatchQueue.main.async {
      let controller =
        NSDocumentController.shared.documents.first?.windowControllers.first
        as? OperatorWindowController
      controller?.startTourIfFirstRun()
    }
    #if DEBUG
      if visualCheck {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
          Task { await self.captureVisualEvidence() }
        }
      }
    #endif
  }
  func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }
  func buildMenu(containerIdentifier: String = AppDelegate.iCloudContainerIdentifier()) {
    CommandRouter.load()
    hasCloudCommands = Self.showsICloudMenus(containerIdentifier)
    let main = NSMenu()
    func menu(_ title: String) -> NSMenu {
      let item = NSMenuItem()
      item.title = title
      let submenu = NSMenu(title: title)
      item.submenu = submenu
      main.addItem(item)
      return submenu
    }
    func add(
      _ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
      modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil
    ) {
      let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
      item.keyEquivalentModifierMask = modifiers
      item.target = target
      menu.addItem(item)
    }
    let app = menu("CueGlass")
    add(app, "About CueGlass", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
    app.addItem(.separator())
    add(app, "Settings…", #selector(showSettings), ",", target: self)
    app.addItem(.separator())
    add(app, "Hide CueGlass", #selector(NSApplication.hide(_:)), "h")
    add(
      app, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h",
      modifiers: [.command, .option])
    add(app, "Show All", #selector(NSApplication.unhideAllApplications(_:)))
    app.addItem(.separator())
    add(app, "Quit CueGlass", #selector(NSApplication.terminate(_:)), "q")
    let file = menu("File")
    add(file, "New", #selector(NSDocumentController.newDocument(_:)), "n")
    add(file, "Open…", #selector(NSDocumentController.openDocument(_:)), "o")
    // NSDocumentController inserts and manages Open Recent beside the standard Open command.
    file.addItem(.separator())
    add(file, "Close", #selector(NSWindow.performClose(_:)), "w")
    add(file, "Save", #selector(NSDocument.save(_:)), "s")
    add(
      file, "Save a Copy…", #selector(NSDocument.saveTo(_:)), "s", modifiers: [.command, .option])
    add(file, "Move To…", #selector(NSDocument.move(_:)))
    add(file, "Browse Versions…", #selector(NSDocument.browseVersions(_:)))
    if hasCloudCommands {
      file.addItem(.separator())
      add(file, "Save to iCloud…", #selector(saveCloudAction), target: self)
      add(file, "Request iCloud Download", #selector(downloadAction), target: self)
      add(file, "Refresh iCloud Status", #selector(refreshCloudAction), target: self)
    }
    let edit = menu("Edit")
    add(edit, "Undo", Selector(("undo:")), "z")
    add(edit, "Redo", Selector(("redo:")), "z", modifiers: [.command, .shift])
    edit.addItem(.separator())
    add(edit, "Cut", #selector(NSText.cut(_:)), "x")
    add(edit, "Copy", #selector(NSText.copy(_:)), "c")
    add(edit, "Paste", #selector(NSText.paste(_:)), "v")
    add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")
    edit.addItem(.separator())
    for (title, key, action, modifiers) in [
      ("Find…", "f", NSTextFinder.Action.showFindInterface, NSEvent.ModifierFlags.command),
      ("Find Next", "g", .nextMatch, .command),
      ("Find Previous", "g", .previousMatch, [.command, .shift]),
    ] {
      add(edit, title, #selector(findInScript(_:)), key, modifiers: modifiers, target: self)
      edit.items.last?.tag = Int(action.rawValue)
    }
    let format = menu("Format")
    add(format, "Bold", #selector(NSFontManager.addFontTrait(_:)), "b")
    format.items.last?.tag = Int(NSFontTraitMask.boldFontMask.rawValue)
    add(format, "Italic", #selector(NSFontManager.addFontTrait(_:)), "i")
    format.items.last?.tag = Int(NSFontTraitMask.italicFontMask.rawValue)
    add(format, "Show Fonts", #selector(NSFontManager.orderFrontFontPanel(_:)), "t")
    for item in format.items { item.target = NSFontManager.shared }
    let playback = menu("Playback")
    func transport(_ command: PlaybackCommand, _ selector: Selector) {
      add(playback, command.title, selector, target: self)
      if let item = playback.items.last {
        CommandRouter.applyShortcut(command.menuShortcut, to: item)
      }
    }
    transport(.toggle, #selector(toggle))
    add(playback, "Stop Take", #selector(stopTakeAction), target: self)
    transport(.restart, #selector(restart))
    transport(.reverse, #selector(reverse))
    playback.addItem(.separator())
    transport(.faster, #selector(faster))
    transport(.slower, #selector(slower))
    transport(.jumpFaster, #selector(jumpFaster))
    transport(.jumpSlower, #selector(jumpSlower))
    playback.addItem(.separator())
    transport(.previousParagraph, #selector(previousParagraph))
    transport(.nextParagraph, #selector(nextParagraph))
    add(playback, "Start Here", #selector(startHere), target: self)
    add(playback, "Return to Rehearsal Mark", #selector(returnToMark), target: self)
    add(playback, "Return to Current Line", #selector(returnToCurrentLine), target: self)
    playback.addItem(.separator())
    add(playback, "Record Shortcut…", #selector(recordShortcutAction), target: self)
    let present = menu("Present")
    present.identifier = .init("CueGlassPresent")
    present.delegate = self
    presentationMenu = present
    menuNeedsUpdate(present)
    for name in [NSWindow.didBecomeKeyNotification, CommandRouter.didChange] {
      NotificationCenter.default.removeObserver(self, name: name, object: nil)
      NotificationCenter.default.addObserver(
        self, selector: #selector(updatePresentationMenu),
        name: name, object: nil)
    }
    let view = menu("View")
    add(view, "Enter Focus Mode", #selector(toggleFocusMode), target: self)
    view.addItem(.separator())
    add(view, "Focus Preview", #selector(focusPreview), target: self)
    add(view, "Focus Playback Controls", #selector(focusPlaybackControls), target: self)
    add(
      view, "Show Inspector", #selector(toggleInspector), "i",
      modifiers: [.command, .control], target: self)
    add(
      view, "Show Controls", #selector(controlsAction), "k",
      modifiers: [.command, .option], target: self)
    let window = menu("Window")
    add(window, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
    add(window, "Zoom", #selector(NSWindow.performZoom(_:)))
    window.addItem(.separator())
    add(window, "Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))
    let help = menu("Help")
    let welcome = NSMenuItem(
      title: "Welcome Tour", action: #selector(welcomeTourAction), keyEquivalent: "")
    welcome.target = self
    help.addItem(welcome)
    NSApp.helpMenu = help
    NSApp.windowsMenu = window
    NSApp.mainMenu = main
  }
  /// Local builds leave the container identifier empty and hide the iCloud commands.
  static func showsICloudMenus(_ identifier: String) -> Bool { !identifier.isEmpty }
  static func iCloudContainerIdentifier(bundle: Bundle = .main) -> String {
    bundle.object(forInfoDictionaryKey: "CueFlowICloudContainerIdentifier") as? String ?? ""
  }
  /// Welcome Tour needs the operator window that would receive the action, idle, with no surface.
  static func welcomeTourEnabled(_ controller: OperatorWindowController?) -> Bool {
    controller?.canPresentTour == true
  }
  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    let controller = current
    let active = controller?.session.snapshot != nil
    let readable = active || controller?.script.hasReadableSource == true
    switch menuItem.action {
    case #selector(showSettings): return settings?.window?.attachedSheet == nil
    case #selector(saveCloudAction), #selector(downloadAction), #selector(refreshCloudAction):
      return hasCloudCommands && controller != nil
    case #selector(welcomeTourAction): return Self.welcomeTourEnabled(controller)
    case #selector(toggleFocusMode):
      let inFocus = controller?.isFocusMode == true
      menuItem.title = inFocus ? "Exit Focus Mode" : "Enter Focus Mode"
      return inFocus || readable
    case #selector(toggleInspector):
      menuItem.title = controller?.isInspectorVisible == true ? "Hide Inspector" : "Show Inspector"
      return controller != nil
    case #selector(controlsAction):
      menuItem.title =
        controller?.panel?.window?.isVisible == true ? "Hide Controls" : "Show Controls"
      return controller != nil
    case #selector(toggle):
      menuItem.title = controller?.state.action.rawValue ?? "Play"
      return readable
    case #selector(stopTakeAction): return active
    case #selector(startHere): return !active && readable
    case #selector(returnToMark): return controller?.state.hasRehearsalMark == true
    case #selector(returnToCurrentLine): return active && controller?.state.pending == false
    case #selector(previousParagraph), #selector(nextParagraph):
      return controller?.state.measuringPreview == false
        && controller?.session.paragraphPositions.isEmpty == false
    case #selector(reverse), #selector(restart): return readable
    case #selector(cameraDockAction):
      menuItem.state = controller?.cameraDock == nil ? .off : .on
      return readable && menuItem.state == .off && controller?.state.displays.isEmpty == false
    case #selector(floatingAction):
      menuItem.state = controller?.selectedPresentationSurface == "floating" ? .on : .off
      return readable && menuItem.state == .off
    case #selector(stopPresenting): return controller?.output != nil || controller?.floating != nil
    case #selector(returnFromCameraDock): return controller?.cameraDock != nil
    default: return controller != nil
    }
  }
  @objc private func updatePresentationMenu(_ notification: Notification) {
    guard let presentationMenu else { return }
    // The key notification can precede NSApp.keyWindow reflecting the new owner.
    if let window = notification.object as? NSWindow {
      OperatorWindowController.populatePresentationMenu(
        presentationMenu,
        for: owner(of: window), delegate: self)
    } else {
      menuNeedsUpdate(presentationMenu)
    }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    guard menu.identifier?.rawValue == "CueGlassPresent" else { return }
    OperatorWindowController.populatePresentationMenu(menu, for: current, delegate: self)
  }
  private func owner(of key: NSWindow) -> OperatorWindowController? {
    if let window = key.windowController as? OperatorWindowController { return window }
    if let panel = key as? PresentationPanel { return panel.operatorController }
    if let output = key as? OutputWindow { return output.operatorController }
    if key.sheetParent != nil || key is ShortcutSheet || key === settings?.window { return nil }
    return NSApp.mainWindow?.windowController as? OperatorWindowController
      ?? PresentationCoordinator.shared.owner
  }
  var keyWindow: () -> NSWindow? = { NSApp.keyWindow }
  var current: OperatorWindowController? {
    if let key = keyWindow() { return owner(of: key) }
    return NSApp.mainWindow?.windowController as? OperatorWindowController
      ?? PresentationCoordinator.shared.owner
  }
  @objc func showSettings() {
    if settings == nil { settings = SettingsWindowController() }
    settings?.showWindow(nil)
    settings?.window?.makeKeyAndOrderFront(nil)
  }
  @objc func presentOnDisplay(_ sender: NSMenuItem) { current?.presentOnDisplay(sender) }
  @objc func stopPresenting() { current?.stopPresenting() }
  @objc func returnFromCameraDock() { current?.returnFromCameraDock() }
  @objc func recordShortcutAction() { current?.recordShortcut(.toggle) }
  @objc func saveCloudAction() { current?.saveCloudAction() }
  @objc func downloadAction() { current?.downloadAction() }
  @objc func refreshCloudAction() { current?.refreshCloudAction() }
  @objc func stopTakeAction() { current?.stopTakeAction() }
  @objc func controlsAction() {
    if let panel = current?.panel?.window, panel.isVisible {
      panel.orderOut(nil)
    } else {
      current?.controlsAction()
    }
  }
  @objc func floatingAction() { current?.floatingAction() }
  @objc func cameraDockAction() { current?.cameraDockAction() }
  @objc func toggleFocusMode() {
    guard let owner = current else { return }
    owner.window?.makeKeyAndOrderFront(nil)
    owner.toggleFocusMode()
  }
  @objc func toggleInspector() { current?.toggleInspector() }
  @objc func findInScript(_ sender: NSMenuItem) {
    guard let owner = current else { return }
    owner.window?.deminiaturize(nil)
    owner.window?.makeKeyAndOrderFront(nil)
    owner.findInScript(sender)
  }
  @objc func startHere() { current?.startHere() }
  @objc func returnToMark() { current?.returnToMark() }
  @objc func returnToCurrentLine() { current?.returnToCurrentLine() }
  @objc func focusPlaybackControls() {
    guard let controller = current, let button = controller.playToolbarButton else { return }
    controller.recordInteraction()
    controller.window?.makeKeyAndOrderFront(nil)
    controller.window?.makeFirstResponder(button)
  }
  @objc func focusPreview() {
    guard let owner = current else { return }
    owner.window?.deminiaturize(nil)
    owner.window?.makeKeyAndOrderFront(nil)
    owner.focusPreview()
  }
  @objc func toggle() { current?.execute(.toggle) }
  @objc func faster() { current?.execute(.faster) }
  @objc func slower() { current?.execute(.slower) }
  @objc func jumpFaster() { current?.execute(.jumpFaster) }
  @objc func jumpSlower() { current?.execute(.jumpSlower) }
  @objc func previousParagraph() { current?.execute(.previousParagraph) }
  @objc func nextParagraph() { current?.execute(.nextParagraph) }
  @objc func reverse() { current?.execute(.reverse) }
  @objc func restart() { current?.execute(.restart) }
  @objc func welcomeTourAction() { current?.welcomeTourAction() }
}

#if DEBUG
  extension AppDelegate {
    /// Developer diagnostic: one launch appearance, cached renders and optional window screenshots.
    func captureVisualEvidence() async {
      guard let directory = ProcessInfo.processInfo.environment["CUEGLASS_VISUAL_ARTIFACTS"],
        let controller = NSDocumentController.shared.documents.first?.windowControllers.first
          as? OperatorWindowController, let window = controller.window
      else {
        print("VISUAL no document window")
        NSApp.terminate(nil)
        return
      }
      if let menu = NSApp.mainMenu?.item(withTitle: "File")?.submenu {
        menu.update()
        print("VISUAL File menu \(menu.items.map(\.title))")
      }
      do {
        controller.script.replaceSource(
          NSAttributedString(
            string:
              "Good morning, and thank you all for being here. Today is about one simple idea: tools should get out of the way.\n\nWhen you record at your desk, the words should sit right under the camera — calm, legible, and at your pace.\n\nSo we built three things. First, a prompter that reads like a page. Second, controls you can reach without looking.\n\nThird, timing you can trust, so you always know how much is left.\n\nLet’s begin with the page itself.",
            attributes: [
              .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.textColor,
              .paragraphStyle: ScriptDocument.newParagraphStyle(),
            ]))
        // One appearance per launch: toggling this window here masked cold-launch bugs.
        let name =
          window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
          ? "dark" : "light"
        do {
          NSApp.activate(ignoringOtherApps: true)
          window.makeKeyAndOrderFront(nil)
          window.makeFirstResponder(nil)
          for take in ["ready", "paused"] {
            controller.stop()
            if take == "paused" {
              try controller.session.prepare(controller.script)
              controller.render()
              try await Task.sleep(for: .milliseconds(300))
              if controller.session.paragraphPositions.count > 1 {
                try controller.session.seek(controller.session.paragraphPositions[1])
                controller.applyCurrentPosition()
              }
              controller.refresh()
            }
            for (width, height) in [(1280.0, 800.0), (1002, 800), (980, 640)] {
              controller.inspectorItem?.isCollapsed =
                width < OperatorWindowController.inspectorMinimumWidth
              try await Task.sleep(for: .milliseconds(100))
              var frame = window.frame
              frame.size = CGSize(width: width, height: height)
              window.setFrame(frame, display: true)
              controller.windowDidResize(
                Notification(name: NSWindow.didResizeNotification, object: window))
              if width >= OperatorWindowController.inspectorMinimumWidth {
                controller.inspectorItem?.isCollapsed = false
              }
              controller.balancePanes()
              NSApp.activate(ignoringOtherApps: true)
              window.makeKeyAndOrderFront(nil)
              window.makeKey()
              try await Task.sleep(for: .milliseconds(300))
              // Collapse/activation can finish a queued native window resize. Capture only
              // after that turn, then apply the requested native dimensions again.
              // This is a native view cache; WindowServer may later adjust the window.
              window.setFrame(frame, display: true)
              controller.balancePanes()
              window.contentView?.layoutSubtreeIfNeeded()
              controller.editor.needsDisplay = true
              window.displayIfNeeded()
              guard let view = window.contentView?.superview,
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
              else { throw CocoaError(.fileWriteUnknown) }
              window.effectiveAppearance.performAsCurrentDrawingAppearance {
                view.cacheDisplay(in: view.bounds, to: bitmap)
              }
              guard let png = bitmap.representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileWriteUnknown)
              }
              try png.write(
                to: URL(fileURLWithPath: directory).appendingPathComponent(
                  "actual-launched-cache-\(Int(width))-\(name)-\(take).png"))
              if ProcessInfo.processInfo.environment["CUEGLASS_VISUAL_SCREENSHOTS"] == "1" {
                let capture = Process()
                capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                capture.arguments = [
                  "-x", "-o", "-l", String(window.windowNumber),
                  URL(fileURLWithPath: directory).appendingPathComponent(
                    "launched-screen-\(Int(width))-\(name)-\(take).png"
                  ).path,
                ]
                try capture.run()
                capture.waitUntilExit()
                print(
                  "VISUAL screen capture exit=\(capture.terminationStatus) window=\(window.windowNumber)"
                )
              }
              for (label, direct) in [
                ("editor", controller.editor as NSView),
                ("takebar", controller.takeBar ?? controller.stageView),
              ] {
                let rect = label == "takebar" ? direct.bounds : direct.visibleRect
                if let rep = direct.bitmapImageRepForCachingDisplay(in: rect) {
                  direct.cacheDisplay(in: rect, to: rep)
                  if let data = rep.representation(using: .png, properties: [:]) {
                    try data.write(
                      to: URL(fileURLWithPath: directory).appendingPathComponent(
                        "direct-\(label)-\(Int(width))-\(name)-\(take).png"))
                  }
                }
              }
              print(
                "EDITOR frame=\(controller.editor.frame) textLength=\(controller.editor.string.utf16.count) textColor=\(String(describing: controller.editor.textColor))"
              )
              print(
                "VISUAL cached-only state=\(take) appearance=\(name) visible=\(window.isVisible) key=\(window.isKeyWindow) frame=\(window.frame) content=\(window.contentLayoutRect) editor=\(controller.editor.enclosingScrollView?.frame ?? .zero) stage=\(controller.stageView.frame) preview=\(controller.preview.frame) inspectorCollapsed=\(controller.inspectorItem?.isCollapsed == true) title=\(window.title)"
              )
              for item in window.toolbar?.items ?? [] {
                print(
                  "TOOLBAR \(item.itemIdentifier.rawValue) frame=\(item.view.map { $0.convert($0.bounds, to: nil) } ?? .zero)"
                )
              }
            }
          }
        }
        controller.close()
        NSApp.terminate(nil)
      } catch let error as NSError {
        print("VISUAL capture error code \(error.code)")
        NSApp.terminate(nil)
      }
    }
  }
#endif
