import AppKit
import CueFlowCore
import SwiftUI

@MainActor final class TakeReadout: ObservableObject {
  @Published var playing = false
  @Published var active = false
  @Published var reversed = false
  static func stamp(_ seconds: Double) -> String {
    let value = Int(max(0, min(360_000_000, seconds.isFinite ? seconds : 0)))
    if value >= 3600 {
      return String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
    return String(format: "%d:%02d", value / 60, value % 60)
  }
  @Published var elapsed = "0:00"
  @Published var remaining = "—"
  @Published var pace = "30 lpm"
  @Published var wpm = "≈ — wpm"
  @Published var status = "Ready"
  @Published var progress = 0.0
}
@MainActor final class ActionButton: NSButton {
  var playbackCommand: PlaybackCommand?
  var invoke: (() -> Void)?
  convenience init(symbol: String, label: String, action: @escaping () -> Void) {
    self.init(frame: .zero)
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
    title = ""
    bezelStyle = .texturedRounded
    refusesFirstResponder = false
    toolTip = label
    setAccessibilityLabel(label)
    target = self
    self.action = #selector(fire)
    invoke = action
    setButtonType(.momentaryPushIn)
  }
  @objc private func fire() { invoke?() }
}
struct ScriptTools: View {
  @ObservedObject var state: OperatorState
  weak var controller: OperatorWindowController?
  @State private var showDropReport = false

  var body: some View {
    VStack(spacing: 0) {
      if !state.dropFailures.isEmpty {
        Divider()
        HStack {
          Label(state.dropSummary, systemImage: "exclamationmark.triangle")
          Spacer(minLength: 4)
          Button("Details") { showDropReport = true }
            .popover(isPresented: $showDropReport) {
              ScrollView {
                Text(state.dropFailures.joined(separator: "\n\n"))
                  .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
              }.padding().frame(width: 330, height: 220)
            }
          Button {
            state.dropFailures.removeAll()
          } label: {
            Image(systemName: "xmark")
          }
          .buttonStyle(.borderless).accessibilityLabel("Dismiss import errors")
        }.controlSize(.small).padding(.horizontal, 14).frame(height: 38)
      }
      Divider()
      HStack {
        if state.empty {
          Button("Open Script…") { NSDocumentController.shared.openDocument(nil) }
          Button("Try a Sample") { controller?.trySample() }
            .disabled(!state.canInsertSample)
          Spacer()
        } else {
          Text("\(state.wordCount) \(state.wordCount == 1 ? "word" : "words")")
            .foregroundStyle(.secondary).monospacedDigit()
          Spacer(minLength: 6)
          if !state.active {
            Button("Start Here") { controller?.startHere() }
              .help("Place the line at the insertion point on the guide and mark it for rehearsal.")
          } else if !state.pending {
            Button("Return to Current Line") { controller?.returnToCurrentLine() }
          }
          if state.hasRehearsalMark {
            Button {
              controller?.returnToMark()
            } label: {
              Image(systemName: "bookmark.fill")
            }
            .help("Return to Rehearsal Mark").accessibilityLabel("Return to Rehearsal Mark")
          }
        }
      }.padding(.horizontal, 14).frame(height: 38).controlSize(.small)
    }
  }
}

struct StageReadout: View {
  @ObservedObject var readout: TakeReadout
  var body: some View {
    HStack(spacing: 16) {
      HStack(spacing: 6) {
        Circle().fill(statusColor)
          .frame(width: 5, height: 5)
        Text(readout.status).font(.system(size: 11, weight: .semibold))
      }.padding(.horizontal, 8).padding(.vertical, 5).background(
        statusColor.opacity(0.12), in: Capsule())
      clock(readout.elapsed, label: "elapsed")
      GeometryReader { geometry in
        ZStack(alignment: .leading) {
          Capsule().fill(.white.opacity(0.12))
          Capsule().fill(.white.opacity(0.65))
            .frame(width: geometry.size.width * min(1, max(0, readout.progress)))
        }
      }.frame(minWidth: 100, idealWidth: 140, maxWidth: 200).frame(height: 3)
      clock(readout.remaining == "—" ? "—" : "−" + readout.remaining, label: "remaining")
      VStack(alignment: .trailing, spacing: 2) {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
          Text(readout.pace.replacingOccurrences(of: " lpm", with: "")).font(
            .system(size: 17, weight: .semibold))
          Text("lpm").font(.system(size: 11))
        }.monospacedDigit()
        if !readout.wpm.contains("—") {
          Text(readout.wpm).font(.system(size: 10)).foregroundStyle(.secondary)
        }
      }
    }.padding(.horizontal, 16).frame(height: 56).foregroundStyle(.primary).background(
      Color(red: 22 / 255, green: 22 / 255, blue: 24 / 255)
    ).environment(\.colorScheme, .dark)
  }
  private var statusColor: Color {
    if readout.playing { return .green }
    return readout.active ? .orange : .secondary
  }
  private func clock(_ value: String, label: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(value).font(.system(size: 13, weight: .medium)).monospacedDigit()
      Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
    }.fixedSize()
  }
}
/// Pale notice over the page while a take holds it read-only (Quiet Studio ①/④).
struct EditorTakeBanner: View {
  weak var controller: OperatorWindowController?
  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(.secondary)
      Text("Editing locked during the take").font(.system(size: 12)).lineLimit(1)
      Spacer(minLength: 8)
      Button("Stop Take") { controller?.stop() }.controlSize(.small)
    }
    .padding(.horizontal, 16).padding(.vertical, 8)
    .background(Color(nsColor: .systemYellow).opacity(0.12))
    .overlay(alignment: .bottom) { Divider() }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Editing locked during the take")
  }
}
extension VoiceFollowUIState {
  var microphoneLabel: String? {
    switch self {
    case .requestingMicrophone: "Waiting for microphone permission"
    case .starting: "Starting microphone…"
    case .listening: "Mic on · Listening"
    case .holding: "Mic on · Holding"
    case .commandPaused: "Mic on · Commands only"
    case .suspended: "Mic off"
    default: nil
    }
  }
}

struct MicrophoneStrip: View {
  @ObservedObject var state: OperatorState
  weak var controller: OperatorWindowController?

  var body: some View {
    if let label = state.voiceState.microphoneLabel {
      HStack(spacing: 10) {
        Label(label, systemImage: microphoneSymbol)
          .font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
          .help(state.voiceMessage)
        Spacer(minLength: 0)
        if state.voiceSuspended {
          Button("Resume") { controller?.startVoiceFollow(resume: true) }
            .accessibilityLabel("Resume Follow Voice")
        }
        Button("Stop Follow Voice") { controller?.stopVoiceFollow() }
      }
      .controlSize(.small)
      .accessibilityElement(children: .contain)
    }
  }

  private var microphoneSymbol: String {
    switch state.voiceState {
    case .suspended: "mic.slash.fill"
    case .starting, .requestingMicrophone: "mic"
    default: "mic.fill"
    }
  }
}

struct StageFooter: View {
  @ObservedObject var state: OperatorState
  weak var controller: OperatorWindowController?
  var noticeStatus: String? { state.hasNotice ? state.status : nil }
  private var paceHint: String {
    func step(_ up: PlaybackCommand, _ down: PlaybackCommand, _ size: Double) -> String? {
      guard let more = CommandRouter.map.shortcuts(for: up).first,
        let less = CommandRouter.map.shortcuts(for: down).first
      else { return nil }
      return "\(more.label) \(less.label)  ±\(Int(size))"
    }
    return [
      step(.faster, .slower, state.fineStep), step(.jumpFaster, .jumpSlower, state.jumpStep),
      "Scroll to scrub and pause",
    ].compactMap { $0 }.joined(separator: "   ·   ")
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Text("Speed").font(.system(size: 11))
        Image(systemName: "tortoise").foregroundStyle(.secondary)
        Slider(
          value: Binding(get: { state.speed }, set: { controller?.setSpeed($0) }),
          in: 2...max(10, state.maximum)
        ).accessibilityLabel("Reading pace in lines per minute")
        Image(systemName: "hare").foregroundStyle(.secondary)
        TextField(
          "LPM", value: Binding(get: { state.speed }, set: { controller?.setSpeed($0) }),
          format: .number.precision(.fractionLength(1))
        ).textFieldStyle(.roundedBorder).frame(width: 54)
        Text("lpm").font(.system(size: 11)).foregroundStyle(.secondary)
      }
      .opacity(state.secondaryControlsHidden ? 0 : 1)
      if !state.contrastWarning.isEmpty || state.highContrastText {
        HStack(spacing: 10) {
          if state.contrastWarning.isEmpty {
            Label("High-contrast text", systemImage: "circle.lefthalf.filled")
          } else {
            Label(state.contrastWarning, systemImage: "exclamationmark.triangle")
          }
          Spacer(minLength: 0)
          Button(state.contrastAction) { controller?.toggleHighContrast() }
            .controlSize(.small)
            .help(
              "For this window and its live output only. Keeps the original formatting in the script."
            )
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      if state.dockLive {
        Label(
          OperatorWindowController.cameraDockCaptureDisclosure,
          systemImage: "rectangle.on.rectangle"
        )
        .font(.callout).fixedSize(horizontal: false, vertical: true)
      }
      if state.calibrating {
        HStack {
          Text("Calibration pattern").font(.headline)
          Spacer()
          Button("Done") { controller?.endCalibration() }
        }
      }
      if state.voiceState.microphoneLabel != nil {
        VStack(alignment: .leading, spacing: 4) {
          MicrophoneStrip(state: state, controller: controller)
          if !state.voiceInputNotice.isEmpty {
            Label(state.voiceInputNotice, systemImage: "exclamationmark.triangle")
              .font(.callout).fixedSize(horizontal: false, vertical: true)
          }
        }.padding(8).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
      }
      if state.pending || noticeStatus != nil {
        // Notices are inline banners, not alerts (Quiet Studio ⑥).
        HStack(alignment: .center, spacing: 10) {
          Image(systemName: state.pending ? "info.circle" : "exclamationmark.circle")
            .foregroundStyle(.secondary)
          VStack(alignment: .leading, spacing: 2) {
            if state.pending {
              Text("A newer version of this script is available.").font(.system(size: 12))
              Text("The current take is unchanged until you load it.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if let noticeStatus {
              Text(noticeStatus).font(.system(size: 11)).foregroundStyle(.secondary)
            }
          }
          Spacer()
          if state.pending {
            Button("Load") { controller?.loadLatest() }.disabled(state.running)
              .accessibilityLabel("Load Latest")
          } else if state.blockedByOtherScript {
            Button("Show Active Script") { controller?.showActiveScript() }.controlSize(.small)
          } else if state.active && !state.running {
            Button(state.action.rawValue) { controller?.toggle() }.controlSize(.small)
          }
        }.padding(10).background(
          RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.1))))
      }
      Text(paceHint)
        .font(.body).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .help("Click the preview to use pace shortcuts. Steps are in lines per minute.")
        .opacity(state.secondaryControlsHidden ? 0 : 1)
    }.padding(16).foregroundStyle(.primary).environment(\.colorScheme, .dark)
  }
}
@MainActor enum CommandRouter {
  static var map = CommandMap()
  static func applyShortcut(_ chord: KeyChord?, to item: NSMenuItem) {
    guard let chord, chord.command else { return }
    let special: [String: Int] = [
      "up": NSUpArrowFunctionKey, "down": NSDownArrowFunctionKey,
      "left": NSLeftArrowFunctionKey, "right": NSRightArrowFunctionKey,
      "pagedown": NSPageDownFunctionKey, "pageup": NSPageUpFunctionKey,
      "home": NSHomeFunctionKey, "end": NSEndFunctionKey,
    ]
    var flags: NSEvent.ModifierFlags = [.command]
    if chord.option { flags.insert(.option) }
    if chord.shift { flags.insert(.shift) }
    if chord.control { flags.insert(.control) }
    let key = special[chord.key].flatMap { UnicodeScalar($0).map(String.init) } ?? chord.key
    guard key.count == 1 else { return }
    item.keyEquivalent = key
    item.keyEquivalentModifierMask = flags
  }

  static func chord(_ event: NSEvent) -> KeyChord {
    let keys: [UInt16: String] = [
      49: "space", 126: "up", 125: "down", 123: "left", 124: "right", 116: "pageup",
      121: "pagedown", 115: "home", 119: "end", 53: "escape", 48: "tab", 36: "return", 76: "return",
    ]
    var key = keys[event.keyCode] ?? event.charactersIgnoringModifiers?.lowercased() ?? ""
    if let special = event.specialKey {
      switch special {
      case .upArrow: key = "up"
      case .downArrow: key = "down"
      case .leftArrow: key = "left"
      case .rightArrow: key = "right"
      case .pageUp: key = "pageup"
      case .pageDown: key = "pagedown"
      case .home: key = "home"
      default: break
      }
    }
    if let scalar = key.unicodeScalars.first, (0xF704...0xF717).contains(scalar.value) {
      key = "f" + String(scalar.value - 0xF704 + 1)
    }
    let flags = event.modifierFlags
    return KeyChord(
      key, shift: flags.contains(.shift), command: flags.contains(.command),
      option: flags.contains(.option), control: flags.contains(.control))
  }
  static func route(_ event: NSEvent, window: NSWindow, controller: OperatorWindowController?)
    -> Bool
  {
    guard let controller else { return false }
    let chord = chord(event)
    if chord.key == "escape", controller.state.calibrating {
      controller.endCalibration()
      return true
    }
    if chord.key == "escape", controller.output != nil || controller.floating != nil {
      controller.hideOutput()
      return true
    }
    if window.firstResponder is ActionButton, ["space", "return"].contains(chord.key) {
      return false
    }
    guard OperatorWindow.acceptsTransport(window.firstResponder),
      let command = map.command(for: chord)
    else { return false }
    controller.execute(command)
    return true
  }
  static let didChange = Notification.Name("CueGlassCommandMapDidChange")
  private static var loaded = false
  static func load() {
    guard !loaded else { return }
    loaded = true
    guard let data = UserDefaults.standard.data(forKey: "commandMap") else { return }
    do { map = try CommandMap.decode(data) } catch let error as NSError {
      NSApp.presentError(error)
    }
  }
  static func install(_ next: CommandMap) throws {
    let data = try JSONEncoder().encode(next)
    map = try CommandMap.decode(data)
    if ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" {
      UserDefaults.standard.set(data, forKey: "commandMap")
    }
    NotificationCenter.default.post(name: didChange, object: nil)
  }

  static func help(for command: PlaybackCommand, action: String? = nil) -> String {
    ([action ?? command.title] + map.shortcuts(for: command).map(\.label)).joined(separator: " · ")
  }
}

extension FrameClamp {
  static func clamp(_ frame: CGRect, to visible: CGRect) -> CGRect {
    let value = clamp(
      Rect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height),
      to: Rect(x: visible.minX, y: visible.minY, width: visible.width, height: visible.height))
    return CGRect(x: value.x, y: value.y, width: value.width, height: value.height)
  }
}

@MainActor final class StudioSurface: NSView {
  override func draw(_ dirtyRect: NSRect) {
    NSColor(srgbRed: 22.0 / 255, green: 22.0 / 255, blue: 24.0 / 255, alpha: 1).setFill()
    dirtyRect.fill()
  }
}

@MainActor final class EditorDecoration: NSView {
  weak var editor: DropEditor?
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) { editor?.drawDecorations(dirtyRect) }
}
