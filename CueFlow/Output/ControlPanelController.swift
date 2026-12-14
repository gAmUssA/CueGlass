import AppKit
import CueFlowCore
import SwiftUI

/// Start on the panel itself so Page Down, arrows and clickers are ready. Tab then
/// moves to each transport button or the pace slider for native keyboard operation.
@MainActor private final class ControlsBackground: NSVisualEffectView {
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) {
    guard let window = window as? PresentationPanel,
      CommandRouter.route(event, window: window, controller: window.operatorController)
    else {
      super.keyDown(with: event)
      return
    }
  }
}

@MainActor final class ControlPanelController: NSWindowController {
  var transportButtons: [ActionButton] = []
  private var microphoneRow: NSView?
  weak var playButton: NSButton?
  weak var operatorController: OperatorWindowController?
  init(controller: OperatorWindowController) {
    operatorController = controller
    let panel = PresentationPanel(
      contentRect: CGRect(x: 150, y: 150, width: 600, height: 116),
      styleMask: [.titled, .closable, .utilityWindow, .hudWindow, .nonactivatingPanel],
      backing: .buffered, defer: false)
    super.init(window: panel)
    panel.title = "Controls"
    panel.operatorController = controller
    panel.hidesOnDeactivate = false
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    panel.isReleasedWhenClosed = false
    panel.becomesKeyOnlyIfNeeded = false
    let material = ControlsBackground()
    material.appearance = NSAppearance(named: .darkAqua)
    material.material = .hudWindow
    material.blendingMode = .behindWindow
    material.state = .active
    let shade = NSView()
    shade.wantsLayer = true
    shade.translatesAutoresizingMaskIntoConstraints = false
    let opaque = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    shade.layer?.backgroundColor =
      NSColor(
        srgbRed: 0.08, green: 0.08, blue: 0.09,
        alpha: opaque ? 1 : 0.72
      ).cgColor
    material.addSubview(shade)
    NSLayoutConstraint.activate([
      shade.leadingAnchor.constraint(equalTo: material.leadingAnchor),
      shade.trailingAnchor.constraint(equalTo: material.trailingAnchor),
      shade.topAnchor.constraint(equalTo: material.topAnchor),
      shade.bottomAnchor.constraint(equalTo: material.bottomAnchor),
    ])
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false
    material.addSubview(stack)
    let row = NSStackView()
    row.spacing = 5
    for command in PlaybackCommand.transportButtons {
      let button = ActionButton(symbol: command.symbol, label: command.title) { [weak controller] in
        controller?.execute(command)
      }
      button.playbackCommand = command
      button.contentTintColor = .white
      transportButtons.append(button)
      button.widthAnchor.constraint(equalToConstant: command == .toggle ? 36 : 26).isActive = true
      button.heightAnchor.constraint(equalToConstant: command == .toggle ? 36 : 24).isActive = true
      if command == .toggle {
        playButton = button
        button.bezelStyle = .circular
        button.bezelColor = .controlAccentColor
        button.contentTintColor = .white
      }
      row.addArrangedSubview(button)
    }
    let timer = NSHostingView(rootView: PanelTimer(readout: controller.readout))
    row.addArrangedSubview(timer)
    row.addArrangedSubview(
      ActionButton(symbol: "macwindow", label: "Show Operator Window") { [weak controller] in
        controller?.window?.makeKeyAndOrderFront(nil)
      })
    stack.addArrangedSubview(row)
    let speed = NSHostingView(
      rootView: PanelPace(
        state: controller.state, readout: controller.readout, controller: controller))
    stack.addArrangedSubview(speed)
    let microphone = NSHostingView(
      rootView: MicrophoneStrip(state: controller.state, controller: controller))
    microphone.isHidden = true
    stack.addArrangedSubview(microphone)
    microphoneRow = microphone
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: material.leadingAnchor, constant: 10),
      stack.trailingAnchor.constraint(equalTo: material.trailingAnchor, constant: -10),
      stack.topAnchor.constraint(equalTo: material.topAnchor, constant: 12),
      stack.bottomAnchor.constraint(lessThanOrEqualTo: material.bottomAnchor, constant: -8),
    ])
    panel.contentView = material
    panel.initialFirstResponder = material
    panel.makeFirstResponder(material)
  }
  required init?(coder: NSCoder) { fatalError("Use init(controller:)") }
  func showMicrophoneStatus(_ show: Bool) {
    guard let window, let microphoneRow, microphoneRow.isHidden == show else { return }
    microphoneRow.isHidden = !show
    window.recalculateKeyViewLoop()
    window.setContentSize(CGSize(width: 600, height: show ? 146 : 116))
    if let screen = window.screen {
      window.setFrame(FrameClamp.clamp(window.frame, to: screen.visibleFrame), display: true)
    }
  }
  func placeSafely() {
    guard let controller = operatorController, let window else { return }
    // Key views of hosted controls only exist after the panel has a window and
    // its row has been laid out. Start on the background for clicker shortcuts.
    defer {
      window.contentView?.layoutSubtreeIfNeeded()
      window.recalculateKeyViewLoop()
    }
    if let dockScreen = controller.cameraDock?.window?.screen {
      var frame = window.frame
      frame.origin = CGPoint(
        x: dockScreen.visibleFrame.midX - frame.width / 2,
        y: dockScreen.visibleFrame.minY + 16)
      window.setFrame(FrameClamp.clamp(frame, to: dockScreen.visibleFrame), display: true)
      window.orderFront(nil)
      return
    }
    let outputScreen = controller.output?.window?.screen
    guard let safe = NSScreen.screens.first(where: { $0 != outputScreen }) else {
      window.orderOut(nil)
      return
    }
    window.setFrame(FrameClamp.clamp(window.frame, to: safe.visibleFrame), display: true)
    if window.screen == outputScreen && outputScreen != nil {
      window.orderOut(nil)
    } else {
      window.orderFront(nil)
    }
  }
}
struct PanelTimer: View {
  @ObservedObject var readout: TakeReadout
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      ReadoutClock(
        stamp: readout.elapsed, seconds: readout.values.elapsed, kind: .elapsed, inline: true)
      ReadoutClock(
        stamp: readout.remaining, seconds: readout.values.remaining, kind: .remaining, inline: true)
    }.frame(minWidth: 120)
  }
}
struct PanelPace: View {
  @ObservedObject var state: OperatorState
  @ObservedObject var readout: TakeReadout
  weak var controller: OperatorWindowController?
  var body: some View {
    HStack(spacing: 8) {
      stepButton(-state.jumpStep)
      stepButton(-state.fineStep)
      Slider(
        value: Binding(get: { state.speed }, set: { controller?.setSpeed($0) }),
        in: 2...state.maximum
      )
      .controlSize(.large).frame(minWidth: 160, maxWidth: .infinity)
      .accessibilityLabel("Reading pace in lines per minute")
      .accessibilityValue("\(TakeReadout.lines(state.speed)) lines per minute")
      stepButton(state.fineStep)
      stepButton(state.jumpStep)
      PaceReadout(readout: readout)
    }
  }

  private func stepButton(_ amount: Double) -> some View {
    let label = TakeReadout.stepLabel(amount)
    return Button((amount < 0 ? "−" : "+") + String(abs(Int(amount)))) {
      controller?.adjustSpeed(amount)
    }
    .buttonStyle(.bordered)
    .frame(minWidth: 32, minHeight: 26)
    .monospacedDigit()
    .accessibilityLabel(label).help(label)
  }
}
