import AppKit
import CueFlowCore
import SwiftUI
import Testing

@testable import CueFlow

@Suite(.serialized) @MainActor struct PolishTests {
  init() { _ = NSApplication.shared }

  @Test func playbackCommandTitles() {
    #expect(PlaybackCommand.toggle.title == "Play / Pause")
    #expect(PlaybackCommand.faster.title == "Faster")
    #expect(PlaybackCommand.slower.title == "Slower")
    #expect(PlaybackCommand.jumpFaster.title == "Faster (large step)")
    #expect(PlaybackCommand.jumpSlower.title == "Slower (large step)")
    #expect(PlaybackCommand.nextParagraph.title == "Next Paragraph")
    #expect(PlaybackCommand.previousParagraph.title == "Previous Paragraph")
    #expect(PlaybackCommand.restart.title == "Restart")
    #expect(PlaybackCommand.reverse.title == "Reverse Direction")
    #expect(PlaybackCommand.exit.title == "Stop Presenting")
    #expect(PlaybackCommand.cameraDock.title == "Camera Dock")
    #expect(PlaybackCommand.allCases.count == 11)
  }

  @Test func instructionsAreNotSavedAsNewScriptContent() throws {
    let document = ScriptDocument()
    let controller = OperatorWindowController(document: document)
    defer { controller.close() }
    #expect(controller.editor.string.isEmpty && document.source.length == 0)
    #expect(controller.state.wordCount == 0 && controller.session.remainingSeconds == nil)
    #expect(!document.isDocumentEdited)
    controller.trySample()
    #expect(document.source.string == ScriptDocument.sampleText)
    document.undoManager?.undo()
    #expect(document.source.string.isEmpty)
  }

  @Test func localBuildHidesICloudMenusAndWindowMenuHasStandardItems() throws {
    let previousMenu = NSApp.mainMenu
    let previousWindows = NSApp.windowsMenu
    let delegate = AppDelegate()
    delegate.buildMenu()
    defer {
      NSApp.mainMenu = previousMenu
      NSApp.windowsMenu = previousWindows
    }
    let main = try #require(NSApp.mainMenu)
    let file = try #require(main.items.first { $0.title == "File" }?.submenu)
    let cloudTitles = ["Save to iCloud…", "Request iCloud Download", "Refresh iCloud Status"]
    file.update()
    #expect(file.items.filter { $0.title == "Open Recent" }.count <= 1)
    for title in cloudTitles { #expect(file.items.allSatisfy { $0.title != title }) }
    #expect(file.items.contains { $0.title == "Save a Copy…" })
    #expect(AppDelegate.showsICloudMenus("") == false)
    #expect(AppDelegate.showsICloudMenus("iCloud.com.example.cueflow"))
    let window = try #require(main.items.first { $0.title == "Window" }?.submenu)
    #expect(window.items.contains { $0.title == "Zoom" })
    #expect(window.items.contains { $0.title == "Bring All to Front" })
    let playback = try #require(main.items.first { $0.title == "Playback" }?.submenu)
    #expect(!playback.items.contains { $0.title == "Present" })
    let present = try #require(main.item(withTitle: "Present")?.submenu)
    #expect(
      present.items.filter { !$0.isSeparatorItem }.map(\.title) == [
        "On Display", "Floating Window", "Camera Dock", "Stop Presenting",
      ])
    delegate.buildMenu(containerIdentifier: "iCloud.io.gamov.cueglass")
    let configured = try #require(NSApp.mainMenu?.item(withTitle: "File")?.submenu)
    for title in cloudTitles {
      let item = try #require(configured.item(withTitle: title))
      #expect(item.target === delegate && !item.isHidden)
    }
    #expect(!playback.items.contains { $0.title == "Show / Hide Output" })
  }

  @Test func operatorCopySaysPresent() {
    #expect(OperatorControls.presentTabTitle == "Present")
    #expect(OperatorControls.previewWhilePresentingTitle == "Match output mirroring and guide")
    #expect(OperatorWindowController.unnamedPresentSurface == "Present")
    #expect(
      OperatorWindowController.presentDisplayDisconnectedRetained
        == "Present display disconnected — position retained")
    #expect(
      OperatorWindowController.presentingStoppedRetained
        == "Presenting stopped — position retained")
    #expect(
      OperatorWindowController.presentDisplayDisconnectedChoose
        == "Present display disconnected — choose a display")
    #expect(
      OperatorWindowController.previewCaption(
        screen: nil, size: CGSize(width: 1280, height: 720), mirrored: false)
        == "Present preview · Local 1280 × 720 · exact present layout, scaled · shown unmirrored")
  }

  @Test func operatorScreenAlertUsesStopPresenting() {
    #expect(
      OperatorWindowController.presentOnOperatorScreenNotice
        == "This screen will be covered. Press Escape or choose Stop Presenting to return.")
  }
}

extension PolishTests {
  /// Set appearance BEFORE constructing the editor/window. Inspect the actual native
  /// controls inside SwiftUI: a Light colorScheme override changes their appearance
  /// even when the hosting view itself correctly inherits Dark from AppKit.
  @Test func inspectorAppearanceAtLaunchAndAfterSwitching() async throws {
    let previousAppearance = NSApp.appearance
    let defaults = UserDefaults.standard
    let previousArguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var controllers: [OperatorWindowController] = []
    var popovers: [NSPopover] = []
    defer {
      // Also runs when a required control is missing or polling times out. Detach
      // hosting roots before restoring appearance while their controllers are alive.
      for popover in popovers {
        popover.close()
        popover.contentViewController = nil
      }
      for controller in controllers {
        controller.close()
        controller.window?.contentViewController = nil
        controller.window?.contentView = nil
      }
      NSApp.appearance = previousAppearance
      defaults.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain)
      // Let already-enqueued SwiftUI teardown finish before releasing unowned targets.
      DispatchQueue.main.async { [controllers, popovers] in
        withExtendedLifetime((controllers, popovers)) {}
      }
    }
    for dark in [true, false] {
      for (tabIndex, tab) in ["text", "playback", "output"].enumerated() {
        for inPopover in [false, true] {
          var arguments = previousArguments
          arguments["inspectorTab"] = tab
          arguments["inspectorCollapsed"] = false
          defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
          let initial: NSAppearance.Name = dark ? .darkAqua : .aqua
          NSApp.appearance = NSAppearance(named: initial)
          let document = ScriptDocument()
          let controller = OperatorWindowController(
            document: document,
            voiceCapabilityOverride: .init(majorVersion: 14, speechTranscriberAvailable: false))
          controllers.append(controller)
          let window = try #require(controller.window)
          let content = try #require(window.contentView)
          window.makeKeyAndOrderFront(nil)
          window.makeFirstResponder(nil)
          let popover = NSPopover()
          popover.animates = false
          popovers.append(popover)
          defer {
            popover.close()
            controller.close()
          }
          let host: NSView
          if inPopover {
            popover.behavior = .applicationDefined
            popover.contentSize = CGSize(width: 300, height: 640)
            let hosting = NSHostingController(
              rootView: OperatorControls(state: controller.state, controller: controller))
            popover.contentViewController = hosting
            popover.show(
              relativeTo: content.bounds, of: content, preferredEdge: .minX)
            host = hosting.view
          } else {
            host = try #require(controller.inspectorItem?.viewController.view)
          }
          let name = "\(dark ? "dark" : "light")-\(tab)-\(inPopover ? "popover" : "column")"
          for appearance in [initial, dark ? .aqua : .darkAqua, initial] {
            if appearance != initial || NSApp.appearance?.name != initial {
              NSApp.appearance = NSAppearance(named: appearance)
            }
            guard
              await settleInspector(host, appearance: appearance, tabIndex: tabIndex, name: name)
            else { return }
            let controls = nativeControls(in: host)
            let tabs = try #require(controls.compactMap { $0 as? NSSegmentedControl }.first)
            #expect(tabs.selectedSegment == tabIndex, "\(name): intended tab must be visible")
            for control in controls {
              #expect(
                control.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == appearance,
                "\(name): \(type(of: control)) must follow \(appearance.rawValue)")
            }
            print("APPEARANCE \(name) \(appearance.rawValue): \(controls.count) native controls")
          }
        }
      }
    }
  }

  private func settleInspector(
    _ host: NSView, appearance: NSAppearance.Name, tabIndex: Int, name: String
  ) async -> Bool {
    for _ in 0..<2000 {
      host.layoutSubtreeIfNeeded()
      let controls = nativeControls(in: host)
      if let tabs = controls.compactMap({ $0 as? NSSegmentedControl }).first,
        tabs.selectedSegment == tabIndex,
        controls.allSatisfy({
          $0.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == appearance
        })
      {
        return true
      }
      await mainTurn()
    }
    Issue.record(
      "\(name): controls did not settle to \(appearance.rawValue) in 2000 main queue turns")
    return false
  }

  private func mainTurn() async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async { continuation.resume() }
    }
  }

  private func nativeControls(in view: NSView) -> [NSControl] {
    ((view as? NSControl).map { [$0] } ?? [])
      + view.subviews.flatMap { nativeControls(in: $0) }
  }
}
