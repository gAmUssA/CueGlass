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
    if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
      material.wantsLayer = true
      material.layer?.backgroundColor =
        NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1).cgColor
    }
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
    window.setContentSize(CGSize(width: 600, height: show ? 146 : 116))
    if let screen = window.screen {
      window.setFrame(FrameClamp.clamp(window.frame, to: screen.visibleFrame), display: true)
    }
  }
  func placeSafely() {
    guard let controller = operatorController, let window else { return }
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
    VStack {
      Text(readout.elapsed).monospacedDigit().font(.system(size: 15, weight: .semibold))
      Text((readout.remaining == "—" ? "—" : "−" + readout.remaining) + " left").font(.caption2)
    }.frame(minWidth: 76)
  }
}
struct PanelPace: View {
  @ObservedObject var state: OperatorState
  @ObservedObject var readout: TakeReadout
  weak var controller: OperatorWindowController?
  var body: some View {
    HStack(spacing: 6) {
      HStack(spacing: 6) {
        ForEach([0, 1], id: \.self) { index in
          let step = index == 0 ? -state.jumpStep : -state.fineStep
          Button("\(Int(step))") { controller?.adjustSpeed(step) }.buttonStyle(.bordered)
            .focusable(false).frame(minWidth: 30, minHeight: 26).monospacedDigit()
        }
        // The pace slider is the control the operator reaches for mid-take; give it the room.
        Slider(
          value: Binding(get: { state.speed }, set: { controller?.setSpeed($0) }),
          in: 2...state.maximum
        )
        .controlSize(.large).frame(minWidth: 200, maxWidth: .infinity)
        .accessibilityLabel("Reading pace")
        .focusable(false)
        ForEach([0, 1], id: \.self) { index in
          let step = index == 0 ? state.fineStep : state.jumpStep
          Button("+\(Int(step))") { controller?.adjustSpeed(step) }.buttonStyle(.bordered)
            .focusable(false).frame(minWidth: 30, minHeight: 26).monospacedDigit()
        }
      }
      // Pace reads inline at the end of the slider row (Quiet Studio ⑧).
      HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(readout.pace.replacingOccurrences(of: " lpm", with: ""))
          .font(.system(size: 17, weight: .semibold))
        Text("lpm" + (readout.wpm.contains("—") ? "" : " " + readout.wpm))
          .font(.system(size: 11)).foregroundStyle(.secondary)
      }.monospacedDigit().fixedSize()
    }
  }
}
