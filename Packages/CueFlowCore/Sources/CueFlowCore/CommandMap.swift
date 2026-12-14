import Foundation

public enum PlaybackCommand: String, Codable, CaseIterable, Sendable {
  case toggle, faster, slower, jumpFaster, jumpSlower, nextParagraph, previousParagraph, restart,
    reverse, exit, cameraDock
}
public struct KeyChord: Codable, Hashable, Sendable {
  public var key: String
  public var shift: Bool, command: Bool, option: Bool, control: Bool
  public init(
    _ key: String, shift: Bool = false, command: Bool = false, option: Bool = false,
    control: Bool = false
  ) {
    self.key = key.lowercased()
    self.shift = shift
    self.command = command
    self.option = option
    self.control = control
  }
  public var label: String {
    let name: String =
      switch key {
      case "up": "↑"
      case "down": "↓"
      case "left": "←"
      case "right": "→"
      case "pageup": "Page Up"
      case "pagedown": "Page Down"
      case "space": "Space"
      case ".": "Period"
      case "escape": "Escape"
      case "home": "Home"
      case "end": "End"
      default: key.uppercased()
      }
    return (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "")
      + (command ? "⌘" : "") + name
  }

  public static let escape = KeyChord("escape")
  public static let cameraDock = KeyChord("d", shift: true, command: true, control: true)

  /// Keep common editing, accessibility, system and app commands available in every window.
  public var reserved: Bool {
    if key == "escape" || key == "tab" || key == "return" { return true }
    if control && option { return true }
    if key == "space" && (control || command) { return true }
    if self == .cameraDock { return false }
    if command {
      if [
        "q", "w", "s", "o", "n", "z", "x", "c", "v", "a", "p", "h", "m", ",", ".",
        "b", "i", "t", "f", "g", "d", "e", "k", "l", "r", "u", "y", "?", "/", "\u{60}",
        "=", "+", "-", "0", "[", "]", "left", "right", "up", "down", "home", "end",
      ].contains(key) {
        return true
      }
      if shift && ["3", "4", "5", "6"].contains(key) { return true }
    }
    return false
  }

  fileprivate var valid: Bool {
    if ["space", "up", "down", "left", "right", "pageup", "pagedown", "home", "end", "escape"]
      .contains(key)
    {
      return true
    }
    if key.hasPrefix("f"), let functionNumber = Int(key.dropFirst()),
      (1...20).contains(functionNumber), key == "f\(functionNumber)"
    {
      return true
    }
    return key.count == 1 && key.utf8.count <= 32 && key == key.lowercased()
      && !key.unicodeScalars.contains {
        $0.properties.generalCategory == .privateUse
          || CharacterSet.controlCharacters.contains($0) || $0.properties.isWhitespace
      }
  }
}
public enum BindingError: Error, Equatable { case conflict, reserved, invalid }
extension PlaybackCommand {
  /// The menu can also be used with the editor focused. Bare clicker keys are preview-only.
  public var menuShortcut: KeyChord? {
    switch self {
    case .toggle: .init("p", command: true, option: true)
    case .faster: .init("up", command: true, option: true)
    case .slower: .init("down", command: true, option: true)
    case .restart: .init("r", command: true, option: true)
    default: nil
    }
  }
}
public struct CommandMap: Codable, Sendable {
  public struct Binding: Codable, Sendable, Equatable {
    public let chord: KeyChord
    public let command: PlaybackCommand
  }
  public private(set) var version = 2
  public private(set) var bindings: [Binding]
  public init() {
    bindings = [
      .init(chord: .init("space"), command: .toggle), .init(chord: .init("b"), command: .toggle),
      .init(chord: .init("."), command: .toggle), .init(chord: .init("up"), command: .faster),
      .init(chord: .init("down"), command: .slower),
      .init(chord: .init("up", shift: true), command: .jumpFaster),
      .init(chord: .init("down", shift: true), command: .jumpSlower),
      .init(chord: .init("pagedown"), command: .nextParagraph),
      .init(chord: .init("right"), command: .nextParagraph),
      .init(chord: .init("pageup"), command: .previousParagraph),
      .init(chord: .init("left"), command: .previousParagraph),
      .init(chord: .init("home"), command: .restart),
      .init(chord: .init("r"), command: .reverse), .init(chord: .init("escape"), command: .exit),
      .init(chord: .cameraDock, command: .cameraDock),
    ]
  }
  public func command(for chord: KeyChord) -> PlaybackCommand? {
    bindings.first { $0.chord == chord }?.command
  }
  public func shortcuts(for command: PlaybackCommand) -> [KeyChord] {
    bindings.compactMap { $0.command == command ? $0.chord : nil }
  }

  public mutating func bind(
    _ chord: KeyChord, to command: PlaybackCommand, replacing old: KeyChord? = nil
  ) throws(BindingError) {
    guard !chord.reserved, old != .escape else { throw BindingError.reserved }
    guard chord.valid else { throw BindingError.invalid }
    guard self.command(for: chord) == nil else { throw BindingError.conflict }
    let binding = Binding(chord: chord, command: command)
    if let old {
      guard let i = bindings.firstIndex(where: { $0.command == command && $0.chord == old }) else {
        throw BindingError.invalid
      }
      bindings[i] = binding
    } else {
      bindings.append(binding)
    }
  }

  public mutating func remove(_ chord: KeyChord) throws(BindingError) {
    guard chord != .escape else { throw BindingError.reserved }
    bindings.removeAll { $0.chord == chord }
  }

  public static func decode(_ data: Data) throws -> Self {
    let value = try JSONDecoder().decode(Self.self, from: data)
    guard value.version == 1 || value.version == 2 else { throw BindingError.invalid }
    var map = Self()
    map.bindings = []
    var migrateDock = false
    var seen: Set<KeyChord> = []
    for binding in value.bindings {
      guard seen.insert(binding.chord).inserted else { throw BindingError.conflict }
      if binding.chord == .escape && binding.command == .exit {
        map.bindings.append(binding)
      } else if value.version == 1 && (binding.chord.reserved || !binding.chord.valid) {
        // Drop only the conflicting aliases, retaining the rest of an older custom map.
        if binding.command == .cameraDock { migrateDock = true }
      } else {
        try map.bind(binding.chord, to: binding.command)
      }
    }
    if map.command(for: .escape) == nil {
      map.bindings.append(.init(chord: .escape, command: .exit))
    }
    if migrateDock, map.command(for: .cameraDock) == nil, map.shortcuts(for: .cameraDock).isEmpty {
      try map.bind(.cameraDock, to: .cameraDock)
    }
    return map
  }
}
