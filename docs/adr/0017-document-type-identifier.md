# Title

`.cueflow` document type identifier `io.gamov.cueglass.script`

# Status

accepted

# Date

2026-12-06

# Context

The `.cueflow` document type used the placeholder identifier `com.example.cueflow.script` in `CFBundleDocumentTypes` / `LSItemContentTypes` and `UTExportedTypeDeclarations` / `UTTypeIdentifier` of `CueFlow/Resources/Info.plist`, in `ScriptDocument.nativeType` and in `Configuration/Info-iCloud.plist.example`. The owner's `fastlane mac beta` upload reached App Store Connect and was rejected with error 90847: identifiers starting with `com.example.` are not allowed. The `ReleaseAppStore` bundle identifier is already `io.gamov.cueglass` (ADR 0016).

Options considered: keep the old identifier as an imported alias for files from earlier builds (rejected: it still starts with `com.example.` and would hit the same rejection), or rename with no alias.

# Decision

The exported type and the editor document type use `io.gamov.cueglass.script`, with no alias for the old identifier. The `.cueflow` extension, the `public.json` conformance, the file format and the local bundle identifier `com.example.cueflow` (`DebugLocal`, `ReleaseLocal`, iCloud configurations) do not change.

A `.cueflow` file written before the rename stays openable. The file bytes are JSON and carry no type identifier, the read path does not branch on the type name, and the new exported type claims the unchanged `cueflow` extension, so Launch Services is expected to map an old file to the new identifier by extension.

`scripts/check-document-type-identifiers.sh` rejects any `com.example.` identifier, case-insensitive, under `LSItemContentTypes` or a `UTTypeIdentifier` (exported or imported). `scripts/test-app-store-config.sh` runs it against the configuration's `INFOPLIST_FILE`, the committed `Configuration` plists, the built Info.plist and the historical `87186a7` Info.plist (must reject).

# Consequences

This removes one known upload rejection. It does not establish that the package validates or uploads; that stays owner-only.

Verified: the core and native tests and the harness pass with the new identifier, and the built `ReleaseAppStore` Info.plist exports `io.gamov.cueglass.script` for `cueflow`. Not verified: a Finder open of a pre-rename file on the owner's Mac. A Mac that still has an older build registered has two exported types claiming `.cueflow`, and which identifier Launch Services returns there is unknown; removing the older build is the expected remedy. The manual test plan carries that row. The gitignored owner copy `Configuration/Info-iCloud.plist`, which the iCloud configurations build from, is not checked by the harness; a copy made before this change still declares the old identifier while `ScriptDocument` reads and writes the new one (inferred, not observed). `docs/ICLOUD_SETUP.md` says to update or re-copy it.

Later work must not reintroduce a `com.example.` document type identifier. Changing the identifier again needs a new ADR.
