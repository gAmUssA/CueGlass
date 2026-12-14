import AppKit
import CueFlowCore
import os

/// AppKit consumes a text undo even when its text view is read-only. Only document
/// operations explicitly marked as presentation changes can run during a take.
@MainActor final class ScriptUndoManager: UndoManager {
  enum PresentationEdit: String {
    case pace = "Change Reading Pace"
    case style = "Change Prompt Style"
  }
  var sourceLocked = false
  private var includesText = false

  func recordTextEdit() {
    guard groupingLevel > 0 else { return }
    includesText = true
    if #available(macOS 15, *) {
      setActionUserInfoValue(false, forKey: .init("CueGlassPresentation"))
    }
  }
  func record(_ action: PresentationEdit) {
    guard !includesText else { return }
    setActionName(action.rawValue)
    if #available(macOS 15, *) {
      setActionUserInfoValue(true, forKey: .init("CueGlassPresentation"))
    }
  }
  override func endUndoGrouping() {
    super.endUndoGrouping()
    if groupingLevel == 0 { includesText = false }
  }
  private func permits(redo: Bool) -> Bool {
    guard sourceLocked else { return true }
    if #available(macOS 15, *) {
      let key = UndoManager.UserInfoKey("CueGlassPresentation")
      let value = redo ? redoActionUserInfoValue(forKey: key) : undoActionUserInfoValue(forKey: key)
      return value as? Bool == true
    }
    // macOS 14 has no per-group metadata. Only our two named operations are safe.
    return PresentationEdit(rawValue: redo ? redoActionName : undoActionName) != nil
  }
  override var canUndo: Bool { super.canUndo && permits(redo: false) }
  override var canRedo: Bool { super.canRedo && permits(redo: true) }
  override func undo() { if permits(redo: false) { super.undo() } }
  override func redo() { if permits(redo: true) { super.redo() } }
}

@MainActor final class ScriptDocument: NSDocument {
  override init() {
    super.init()
    undoManager = ScriptUndoManager()
  }
  // Keep the proposed name separate from the import URL. AppKit uniquifies draft
  // names, offers one on first Save and switches to the saved file name afterwards.
  fileprivate var importedName: String?
  var isImportedDraft: Bool { importedName != nil && fileURL == nil }
  override func defaultDraftName() -> String {
    importedName ?? super.defaultDraftName()
  }
  var scriptUndo: ScriptUndoManager? { undoManager as? ScriptUndoManager }
  var hasReadableSource: Bool { source.string.contains { !$0.isWhitespace } }
  static let emptyScriptError = NSError(
    domain: "CueGlass", code: 6,
    userInfo: [
      NSLocalizedDescriptionKey: "Type, paste or drop a TXT or RTF script into the editor to begin."
    ])

  static let nativeType = "io.gamov.cueglass.script"
  static let replaced = Notification.Name("CueFlowDocumentReplaced")
  var source = NSAttributedString()
  static let sampleText = """
    Welcome to CueGlass.

    Look at the reading guide. Take a breath, then try reading these words at your natural pace.

    If you are catching up with the script, slow it down. If you are waiting for the next line, speed it up.

    Pause for a moment. When you are ready, pick up where you left off.
    """
  static func plainText(_ text: String) -> NSAttributedString {
    NSAttributedString(
      string: text,
      attributes: [
        .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.textColor,
        .paragraphStyle: newParagraphStyle(),
      ])
  }
  static func newParagraphStyle() -> NSParagraphStyle {
    let paragraph = NSMutableParagraphStyle()
    paragraph.minimumLineHeight = 22
    paragraph.maximumLineHeight = 22
    return paragraph
  }
  var model = ScriptDocumentModel(rtf: Data("{\\rtf1 }".utf8))
  private(set) var revision = 0
  private nonisolated let saveSafety = OSAllocatedUnfairLock<String?>(initialState: nil)
  nonisolated var saveBlockedReason: String? {
    get { saveSafety.withLock { $0 } }
    set { saveSafety.withLock { $0 = newValue } }
  }
  override func canAsynchronouslyWrite(
    to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
  ) -> Bool { false }
  var notice = ""
  var cloudStatus: CloudStatus = .local
  override class var autosavesInPlace: Bool { true }
  override class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { false }
  override class var readableTypes: [String] { [nativeType, "public.plain-text", "public.rtf"] }
  override class var writableTypes: [String] { [nativeType] }
  override func makeWindowControllers() {
    addWindowController(OperatorWindowController(document: self))
  }
  func replaceSource(_ next: NSAttributedString, registerUndo: Bool = true) {
    let previous = source.copy() as! NSAttributedString
    if registerUndo {
      undoManager?.registerUndo(withTarget: self) { $0.replaceSource(previous) }
      undoManager?.setActionName("Edit Script")
    }
    scriptUndo?.recordTextEdit()
    source = next.copy() as! NSAttributedString
    revision += 1
    NotificationCenter.default.post(name: Self.replaced, object: self)
  }
  func setStyle(_ style: ReadingStyle) {
    let old = model.readingStyle
    undoManager?.registerUndo(withTarget: self) { $0.setStyle(old) }
    scriptUndo?.record(.style)
    model.readingStyle = style
    NotificationCenter.default.post(name: Self.replaced, object: self)
  }
  func setPreferredSpeed(_ linesPerMinute: Double) {
    let old = model.preferredSpeedLinesPerMinute
    undoManager?.registerUndo(withTarget: self) { $0.setPreferredSpeed(old) }
    scriptUndo?.record(.pace)
    model.preferredSpeedLinesPerMinute = linesPerMinute
  }
  override func data(ofType typeName: String) throws -> Data {
    var next = model
    next.content.data = try source.data(
      from: NSRange(location: 0, length: source.length),
      documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    return try ScriptFileCodec.encode(next)
  }
  private nonisolated func protectRejectedRead(_ error: Error) {
    saveBlockedReason =
      "The on-disk revision could not be loaded. This take and source are kept. Save a Copy to another path before recovering the original."
  }
  nonisolated override func read(from url: URL, ofType typeName: String) throws {
    do {
      let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
      guard values.isRegularFile == true else { throw ImportError.unsupported }
      guard let bytes = values.fileSize, bytes <= ScriptFileCodec.maximumBytes else {
        throw ScriptFileError.tooLarge
      }
      try super.read(from: url, ofType: typeName)
    } catch let error as NSError {
      protectRejectedRead(error)
      throw error
    }
  }
  nonisolated override func read(from data: Data, ofType typeName: String) throws {
    do {
      let decoded = try ScriptFileCodec.decode(data)
      try MainActor.assumeIsolated {
        let result = try ScriptImporter.decodeRTF(decoded.model.content.data)
        model = decoded.model
        source = result.attributed
        revision += 1
        saveBlockedReason = nil
        notice =
          (decoded.adjustedFields.isEmpty
          ? [] : ["Adjusted fields: " + decoded.adjustedFields.joined(separator: ", ")]).joined()
          + result.warnings.joined(separator: " ")
        NotificationCenter.default.post(name: Self.replaced, object: self)
      }
    } catch let error as NSError {
      protectRejectedRead(error)
      throw error
    }
  }
  override func checkAutosavingSafety() throws {
    if let reason = saveBlockedReason {
      throw NSError(domain: "CueGlass", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
    }
    try super.checkAutosavingSafety()
  }
  override func writeSafely(
    to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
  ) throws {
    let overwritesOriginal =
      fileURL.map { $0.resolvingSymlinksInPath() == url.resolvingSymlinksInPath() } ?? false
    if let reason = saveBlockedReason, saveOperation != .saveToOperation || overwritesOriginal {
      throw NSError(domain: "CueGlass", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
    }
    try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
  }
  nonisolated override var observedPresentedItemUbiquityAttributes: Set<URLResourceKey> {
    CloudMetadata.keys
  }
  nonisolated override func presentedItemDidChangeUbiquityAttributes(
    _ attributes: Set<URLResourceKey>
  ) {
    super.presentedItemDidChangeUbiquityAttributes(attributes)
    Task { @MainActor [weak self] in await self?.refreshCloudStatus() }
  }
  func refreshCloudStatus() async {
    guard let fileURL else {
      cloudStatus = .local
      return
    }
    do {
      cloudStatus = CloudStatus.map(try await DocumentStorageService.shared.metadata(fileURL))
    } catch let error as NSError {
      cloudStatus = .error
      notice = "Could not read iCloud status (\(error.code)). Use Save a Copy to keep local work."
    }
    NotificationCenter.default.post(name: Self.replaced, object: self)
  }
}

@MainActor final class CueFlowDocumentController: NSDocumentController {
  override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument
  {
    if ["txt", "rtf"].contains(url.pathExtension.lowercased()) {
      let result = try ScriptImporter.interactive(url)
      if !result.warnings.isEmpty {
        let alert = NSAlert()
        alert.messageText = "Presentation simplification"
        alert.informativeText = result.warnings.joined(separator: "\n")
        alert.addButton(withTitle: "Import")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { throw CocoaError(.userCancelled) }
      }
      let doc = ScriptDocument()
      doc.source = result.attributed
      doc.model.title = url.deletingPathExtension().lastPathComponent
      doc.importedName = doc.model.title
      doc.notice = result.warnings.joined(separator: " ")
      doc.fileType = ScriptDocument.nativeType
      doc.updateChangeCount(.changeDone)
      return doc
    }
    let values = try url.resourceValues(forKeys: [
      .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
    ])
    if values.isUbiquitousItem == true, values.ubiquitousItemDownloadingStatus == .notDownloaded {
      Task {
        do { try await DocumentStorageService.shared.download(url) } catch let error as NSError {
          NSApp.presentError(error)
        }
      }
      throw NSError(
        domain: "CueGlass", code: 3,
        userInfo: [
          NSLocalizedDescriptionKey:
            "This script is downloading from iCloud. Open it again when the download finishes. Local scripts remain available offline."
        ])
    }
    return try super.makeDocument(withContentsOf: url, ofType: typeName)
  }
}
