import AppKit
import CueFlowCore
import SwiftUI

/// Operator controls that can change across all open scripts without moving the
/// playhead. Pace, type and destination stay with the owning window.
@MainActor final class OperatorPreferences: ObservableObject {
  static let shared = OperatorPreferences()
  static let didChange = Notification.Name("CueGlassOperatorPreferencesDidChange")
  @Published var fineStep: Double { didSet { changed(fineStep, key: "fineStep") } }
  @Published var jumpStep: Double { didSet { changed(jumpStep, key: "jumpStep") } }
  @Published var hideControls: Bool { didSet { changed(hideControls, key: "hideControls") } }

  private init() {
    let defaults = UserDefaults.standard
    func step(_ name: String, fallback: Double, maximum: Double) -> Double {
      guard let value = defaults.object(forKey: name) as? Double, value.isFinite else {
        return fallback
      }
      return min(maximum, max(1, value.rounded()))
    }
    fineStep = step("fineStep", fallback: 1, maximum: 10)
    jumpStep = step("jumpStep", fallback: 10, maximum: 60)
    hideControls = defaults.bool(forKey: "hideControls")
  }

  private func changed(_ value: Any, key: String) {
    Self.store(value, key: key)
    NotificationCenter.default.post(name: Self.didChange, object: nil)
  }

  static func store(_ value: Any, key: String) {
    if ProcessInfo.processInfo.environment["CUEFLOW_EPHEMERAL"] != "1" {
      UserDefaults.standard.set(value, forKey: key)
    }
  }
}

@MainActor final class SettingsWindowController: NSWindowController {
  init() {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 510, height: 600),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    super.init(window: window)
    window.title = "CueGlass Settings"
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(
      rootView: OperatorSettings {
        [weak window] command in
        if let window { ShortcutSheet.show(for: command, in: window) }
      })
    if let available = window.screen?.visibleFrame.height, available < window.frame.height {
      window.setContentSize(NSSize(width: 510, height: max(300, available - 48)))
    }
    window.center()
  }
  required init?(coder: NSCoder) { fatalError("Use init()") }
}

struct OperatorSettings: View {
  @ObservedObject private var preferences = OperatorPreferences.shared
  @State private var selected = PlaybackCommand.toggle
  @State private var shortcuts = CommandRouter.map
  @State private var confirmReset = false
  @State private var error: String?
  let record: (PlaybackCommand) -> Void

  var body: some View {
    Form {
      Section {
        Stepper(value: $preferences.fineStep, in: 1...10) {
          LabeledContent("Fine step", value: step(preferences.fineStep))
        }
        Stepper(value: $preferences.jumpStep, in: 1...60) {
          LabeledContent("Large step", value: step(preferences.jumpStep))
        }
        Toggle("Hide extra controls while playing", isOn: $preferences.hideControls)
      } header: {
        Text("Playback")
      } footer: {
        Text(
          "Applies to all scripts. After two seconds of inactivity, pace and navigation hide. Pause, Present and the Controls window stay visible."
        )
      }

      Section {
        Picker("Command", selection: $selected) {
          ForEach(PlaybackCommand.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        if let fixed = selected.menuShortcut {
          LabeledContent("Menu shortcut", value: fixed.label)
        }
        ForEach(shortcuts.shortcuts(for: selected), id: \.self) { key in
          HStack {
            Text(key.label).monospaced()
            Spacer()
            if key == .escape {
              Text("Always available").foregroundStyle(.secondary)
            } else {
              Button("Remove") { remove(key) }
                .accessibilityLabel("Remove \(key.label) from \(selected.title)")
            }
          }
        }
        HStack {
          Button("Restore Default Shortcuts…") { confirmReset = true }
          Spacer()
          Button("Record Shortcut…") { record(selected) }
        }
        if let error { Label(error, systemImage: "exclamationmark.triangle") }
      } header: {
        Text("Keyboard and Clicker")
      } footer: {
        Text(
          "Click the preview or choose View ▸ Focus Preview before using clicker keys. Shortcuts work only in CueGlass."
        )
      }
    }
    .formStyle(.grouped)
    .frame(width: 510).frame(minHeight: 300, idealHeight: 600)
    .onReceive(NotificationCenter.default.publisher(for: CommandRouter.didChange)) { _ in
      shortcuts = CommandRouter.map
      error = nil
    }
    .confirmationDialog("Restore default shortcuts?", isPresented: $confirmReset) {
      Button("Restore Defaults", role: .destructive) { save(CommandMap()) }
    } message: {
      Text("This replaces your custom keyboard and clicker shortcuts in all open scripts.")
    }
  }
  private func step(_ amount: Double) -> String {
    "\(Int(amount)) \(amount == 1 ? "line" : "lines") per minute"
  }
  private func remove(_ key: KeyChord) {
    var next = CommandRouter.map
    do throws(BindingError) {
      try next.remove(key)
      save(next)
    } catch let error {
      self.error =
        error == .reserved
        ? "This shortcut must stay available." : "Choose a shortcut from the list and try again."
    }
  }
  private func save(_ next: CommandMap) {
    do { try CommandRouter.install(next) } catch let error as NSError {
      self.error = "Couldn’t save shortcuts. " + error.localizedDescription
    }
  }
}
