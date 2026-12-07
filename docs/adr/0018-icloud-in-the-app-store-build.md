# Title

iCloud Documents in the App Store build

# Status

proposed

# Date

2026-12-06

# Context

ADR 0003 defines the existing NSDocument/iCloud Drive storage design. The App Store configuration from ADR 0016 has an empty container identifier and no iCloud entitlements, so the existing storage integration is unavailable to TestFlight builds. The app reads `CueFlowICloudContainerIdentifier`; no Swift storage change is needed.

ADR 0015 says iCloud entitlements stay out of the first App Store build. Its status is still **proposed**. The architecture-decisions rule's immutability requirement applies only once a record is accepted; nevertheless, this new record preserves 0015's Decision and history and explicitly amends that exclusion. It also amends ADR 0016's three-entitlement set and shared non-iCloud Info.plist topology. Neither earlier record's Decision is rewritten.

# Decision

- Configure `ReleaseAppStore` with the **proposed** identifier `iCloud.io.gamov.cueglass`. This is not evidence that the owner has registered the container. Set `CUEFLOW_ICLOUD_CONTAINER` in `Configuration/AppStore.xcconfig` and add literal singleton arrays for `com.apple.developer.icloud-container-identifiers` and `com.apple.developer.ubiquity-container-identifiers` to `CueFlow-AppStore.entitlements`, plus `com.apple.developer.icloud-services` = `[CloudDocuments]`. Retain the three sandbox entitlements, hardened runtime and `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`. The microphone question in ADR 0015 remains open.
- Use a dedicated `Configuration/Info-AppStore.plist`, selected by both the xcconfig and an explicit `ReleaseAppStore` target override in `project.yml`. XcodeGen otherwise infers the Local plist at target level, which overrides the xcconfig. Regenerate the committed project. Copy the existing plist intact and add `NSUbiquitousContainers` with the literal dictionary key `iCloud.io.gamov.cueglass`, public document scope, display name `CueGlass`, and folder levels `Any`. Keep the existing `CueFlowICloudContainerIdentifier` string value as `$(CUEFLOW_ICLOUD_CONTAINER)`, which Xcode expands. Never depend on dictionary-key expansion. Preserve document ranks, UTIs, microphone text and all other existing keys.
- Keep `DebugLocal` and `ReleaseLocal` on their existing plist, empty container setting and Local entitlements: they continue to report iCloud not configured. Keep owner-configured `DebugICloud` / `ReleaseICloud` separate and unchanged.
- Check the processed unsigned App Store plist against the literal container and the entitlements file selected by `CODE_SIGN_ENTITLEMENTS`. Build both Local configurations and check their processed plists and selected entitlements remain iCloud-free. The checker returns 1 for a mismatch and 2 for unreadable/malformed input or a failed query; neither counts as success. Regression cases use the normal CLI with real historical files, independently reverted additions, invalid values/types, dictionary keys containing build-variable text, Local contamination and failed plist queries.
- Keep the Fastfile and its manual-signing checker unchanged: export already maps `io.gamov.cueglass` to the configurable profile name, and no export option assumes the old entitlement set. The owner must register the proposed container, enable iCloud Documents and associate it with the app ID, then regenerate and install the App Store provisioning profile with that capability/container. Reusing the name `CueGlass Mac App Store` needs no code change; a different name can use `APP_STORE_PROVISIONING_PROFILE`. Refresh development provisioning for archive signing as needed. Until the profile is updated, `mac beta` will fail at export with the old profile (archive signing may fail earlier).

# Consequences

The App Store build requests integrated iCloud Documents; this configuration change does not prove sync works. **Sync is NOT verified:** no signed iCloud build, no two-Mac delivery/offline test, and no real conflict evidence have been produced. An unsigned app has no embedded signed entitlements; the automated check validates its processed plist and selected signing input only. It cannot validate portal registration, provisioning or a signature.

Owner/hardware bean `cueglass-ykl0` retains the portal, signed-build, two-Mac, account-change, offline and conflict gates. Task `cueglass-e6tb` tracks this implementation and stays in-progress for independent review and owner acceptance. No fastlane lane, upload or credential access is part of this change.

The dedicated plist duplicates common metadata; changes to common document declarations or privacy strings must keep both Local and App Store plists current. The build harness continues checking document identifiers and ranks for the configured plist and built app. ADR 0003's immutable-take, coordinated saving, explicit reload and non-destructive conflict contracts are unchanged.
