import AppKit
import CueFlowCore
import SwiftUI

/// Only state transitions produce speech. Timer values and changing countdown
/// digits remain queryable without announcing every update.
struct OperatorTransition: Equatable {
  var playback: PlaybackSession.State = .idle
  var action: TransportAction = .play
  var voice: VoiceFollowUIState = .hidden
  var pendingRevision = false
  var destination: String?

  func announcement(after previous: Self) -> String? {
    var parts: [String] = []
    if destination != previous.destination {
      parts.append(destination.map { "Presenting on \($0)" } ?? "Local preview")
    }
    if playback != previous.playback || action != previous.action {
      switch playback {
      case .idle:
        if previous.playback != .idle { parts.append("Take stopped. Editing available") }
      case .running: parts.append("Playing. Pause available")
      case .countingDown: parts.append("Countdown started. Cancel Countdown available")
      case .paused:
        if previous.playback == .countingDown { parts.append("Countdown canceled") }
        switch action {
        case .cancelStart: parts.append("Preparing. Cancel Start available")
        case .restart: parts.append("End of script. Restart available")
        case .playForward: parts.append("Start of script. Play Forward available")
        default: parts.append("Paused. \(action.rawValue) available")
        }
      }
    }
    if voice.microphoneLabel != previous.voice.microphoneLabel {
      if let label = voice.microphoneLabel {
        parts.append(label)
      } else {
        switch previous.voice {
        case .suspended: break
        default: parts.append("Microphone off")
        }
      }
    }
    if pendingRevision && !previous.pendingRevision {
      parts.append("A newer script is available. The current take is unchanged")
    }
    return parts.isEmpty ? nil : parts.joined(separator: ". ") + "."
  }
}

@MainActor final class TakeReadout: ObservableObject {
  struct Values: Equatable {
    var elapsed = 0
    var remaining: Int?
    var effectivePace = 30.0
    var estimatedWPM: Double?
    var paceLimited = false
    var status = "Ready"
    var playing = false
    var active = false
    var progress = 0.0
  }

  @Published private(set) var values = Values()
  func update(_ next: Values) {
    if values != next { values = next }
  }
  var status: String { values.status }
  var elapsed: String { Self.stamp(Double(values.elapsed)) }
  var remaining: String { values.remaining.map { Self.stamp(Double($0)) } ?? "—" }
  var pace: String { Self.lines(values.effectivePace) + " lines/min" }
  var paceHelp: String {
    var help =
      values.paceLimited
      ? "This layout or the maximum speed limits the effective pace."
      : "The pace is measured in lines per minute."
    if let estimate = values.estimatedWPM {
      help +=
        " About \(estimate.formatted(.number.precision(.fractionLength(0)))) words per minute for this script."
    }
    return help
  }

  static func lines(_ rate: Double) -> String {
    rate.formatted(.number.precision(.fractionLength(0...1)))
  }
  static func stepLabel(_ step: Double) -> String {
    let amount = abs(Int(step))
    let direction = step < 0 ? "Decrease" : "Increase"
    return "\(direction) speed by \(amount) \(amount == 1 ? "line" : "lines") per minute"
  }
  static func spoken(_ seconds: Int?) -> String {
    guard let seconds else { return "Unavailable" }
    return Duration.seconds(seconds).formatted(
      .units(allowed: [.hours, .minutes, .seconds], width: .wide))
  }
  static func seconds(_ duration: Double) -> Int {
    Int(max(0, min(360_000_000, duration.isFinite ? duration : 0)))
  }
  static func stamp(_ seconds: Double) -> String {
    let value = Self.seconds(seconds)
    if value >= 3600 {
      return String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
    return String(format: "%d:%02d", value / 60, value % 60)
  }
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
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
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
          if state.measuringPreview {
            Text("Updating…").foregroundStyle(.secondary)
          } else {
            Text("\(state.wordCount) \(state.wordCount == 1 ? "word" : "words")")
              .foregroundStyle(.secondary).monospacedDigit()
          }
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

struct ReadoutClock: View {
  let stamp: String
  let seconds: Int?
  enum Kind: String { case elapsed, remaining }
  let kind: Kind
  var inline = false
  var body: some View {
    let layout =
      inline
      ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))
      : AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
    layout {
      Text(stamp).monospacedDigit().font(.system(size: inline ? 13 : 15, weight: .semibold))
        .accessibilityLabel(kind == .elapsed ? "Elapsed time" : "Remaining time")
        .accessibilityValue(TakeReadout.spoken(seconds))
      Text(kind.rawValue).font(.body).foregroundStyle(Color(white: 0.8)).accessibilityHidden(true)
    }
    .fixedSize()
  }
}

struct PaceReadout: View {
  @ObservedObject var readout: TakeReadout
  var body: some View {
    VStack(alignment: .trailing, spacing: 1) {
      Text(readout.pace).font(.body.weight(.semibold)).monospacedDigit()
        .accessibilityLabel("Effective speed")
        .accessibilityValue("\(TakeReadout.lines(readout.values.effectivePace)) lines per minute")
      if readout.values.paceLimited {
        Text("Limited").font(.body)
          .accessibilityLabel("Speed limited by layout or maximum")
      }
    }.fixedSize().help(readout.paceHelp)
  }
}

struct StageReadout: View {
  @ObservedObject var readout: TakeReadout
  var body: some View {
    let value = readout.values
    VStack(spacing: 5) {
      HStack(spacing: 10) {
        HStack(spacing: 6) {
          Circle().fill(statusColor).frame(width: 7, height: 7).accessibilityHidden(true)
          Text(readout.status).font(.body.weight(.semibold)).lineLimit(2)
        }
        Spacer(minLength: 0)
        ReadoutClock(stamp: readout.elapsed, seconds: value.elapsed, kind: .elapsed)
        Spacer(minLength: 0)
        ReadoutClock(stamp: readout.remaining, seconds: value.remaining, kind: .remaining)
        Spacer(minLength: 0)
        PaceReadout(readout: readout)
      }
      ProgressView(value: value.progress, total: 1)
        .progressViewStyle(.linear).controlSize(.small)
        .accessibilityLabel("Script progress")
        .accessibilityValue(value.progress.formatted(.percent.precision(.fractionLength(0))))
    }
    .padding(.horizontal, 16).foregroundStyle(.primary)
    .environment(\.colorScheme, .dark)
  }
  private var statusColor: Color {
    if readout.values.playing { return .green }
    return readout.values.active ? .orange : .secondary
  }
}

/// Pale notice over the page while a take holds it read-only (Quiet Studio ①/④).
struct EditorTakeBanner: View {
  weak var controller: OperatorWindowController?
  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "lock.fill").font(.body).foregroundStyle(.secondary).accessibilityHidden(
        true)
      Text("Editing locked during the take").font(.body).lineLimit(2).accessibilityHidden(true)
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
        Text("Speed").font(.body).accessibilityHidden(true)
        Image(systemName: "tortoise").foregroundStyle(.secondary).accessibilityHidden(true)
        Slider(
          value: Binding(get: { state.speed }, set: { controller?.setSpeed($0) }),
          in: 2...max(10, state.maximum)
        ).accessibilityLabel("Reading pace in lines per minute")
          .accessibilityValue("\(TakeReadout.lines(state.speed)) lines per minute")
        Image(systemName: "hare").foregroundStyle(.secondary).accessibilityHidden(true)
        TextField(
          "Speed", value: Binding(get: { state.speed }, set: { controller?.setSpeed($0) }),
          format: .number.precision(.fractionLength(0...1))
        )
        .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 58)
        .multilineTextAlignment(.trailing).monospacedDigit()
        .accessibilityLabel("Speed in lines per minute")
        Text("lines/min").font(.body).foregroundStyle(Color(white: 0.8)).accessibilityHidden(true)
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
          if let count = controller?.calibrationLineEstimate {
            Text(
              count == 0
                ? "Less than one line" : count == 1 ? "About one line" : "About \(count) lines"
            )
            .help(
              "Estimated from the prompt font and line spacing. Paragraph gaps and larger words can reduce the number of visible lines."
            )
          }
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
              Text(
                state.running
                  ? "A newer script is available. Pause to load it."
                  : "A newer script is available. This take stays unchanged until you load it."
              )
              .font(.body).fixedSize(horizontal: false, vertical: true)
            }
            if let noticeStatus {
              Text(noticeStatus).font(.body).fixedSize(horizontal: false, vertical: true)
            }
          }
          Spacer()
          if state.pending {
            Button("Load Latest") { controller?.loadLatest() }.disabled(state.running)
              .accessibilityLabel("Load Latest")
          } else if state.blockedByOtherScript {
            Button("Show Active Script") { controller?.showActiveScript() }.controlSize(.small)
          } else if state.active && !state.running && !state.timerPending {
            Button(state.action.rawValue) { controller?.toggle() }.controlSize(.small)
          }
        }.padding(10).background(
          RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.1))))
      }
      if state.timerPending {
        HStack {
          Spacer()
          Button("Cancel Timing") { controller?.turnOffTimedScrolling() }.controlSize(.small)
        }
      } else if let duration = state.timedDuration {
        HStack {
          Label("Finish in \(TakeReadout.stamp(duration))", systemImage: "timer")
            .monospacedDigit()
            .accessibilityLabel("Timed Scrolling")
            .accessibilityValue(TakeReadout.spoken(TakeReadout.seconds(duration)))
          Spacer()
          Button("Turn Off") { controller?.turnOffTimedScrolling() }
            .controlSize(.small).accessibilityLabel("Turn Off Timed Scrolling")
        }
      } else if !state.pending && !state.hasNotice && state.voiceState.microphoneLabel == nil {
        Text(paceHint)
          .font(.body).foregroundStyle(Color(white: 0.8))
          .fixedSize(horizontal: false, vertical: true)
          .help("Click the preview to use pace shortcuts. Steps are in lines per minute.")
          .opacity(state.secondaryControlsHidden ? 0 : 1)
      }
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
    if chord.key == "escape", controller.isFocusMode {
      controller.toggleFocusMode()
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
