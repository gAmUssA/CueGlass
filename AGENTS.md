# CueGlass Agent and Maintainer Guide

This file keeps build instructions and implementation context out of the user-facing README. Before changing application behavior, read the relevant architecture decision and check [current implementation evidence](docs/IMPLEMENTATION_STATUS.md) and the [manual test plan](docs/MANUAL_TEST_PLAN.md).

## Project map

- The product is CueGlass. The built application is `CueGlass.app` with executable `CueGlass`; the Xcode project, scheme, Swift module, local bundle identifier, and `.cueflow` extension retain the internal CueFlow names. The `.cueflow` document type identifier is `io.gamov.cueglass.script` (ADR 0017).
- `CueFlow/` contains the AppKit document, editor, playback, presentation, and storage layers.
- `Packages/CueFlowCore/` contains Foundation-only document, command, and timeline contracts.
- `CueFlowTests/` contains native AppKit integration tests; the core package has its own Swift Testing suite.
- `project.yml` is the XcodeGen project specification. The generated `CueFlow.xcodeproj` and shared scheme are committed; regenerating them is not needed for an ordinary build.
- `docs/adr/` records accepted architecture decisions. Add a new ADR when a change alters a documented contract rather than rewriting the earlier decision.
- `.beans/` tracks implementation and acceptance work. Keep the relevant Bean current, and do not mark the MVP milestone complete while its accepted verification gates remain open.

## Build and verify

The native app requires Apple's Xcode command-line toolchain, macOS SDK, and AppKit. The Foundation-only core can also be tested with Swift Package Manager. No Xcode GUI interaction is needed for these commands.

Build the local app and run it:

```sh
xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration DebugLocal \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/Xcode build
open .build/Xcode/Build/Products/DebugLocal/CueGlass.app
```

Run core and native tests:

```sh
swift test --package-path Packages/CueFlowCore --scratch-path .build/core
TEST_RUNNER_CUEFLOW_EPHEMERAL=1 CUEFLOW_EPHEMERAL=1 xcodebuild \
  -project CueFlow.xcodeproj -scheme CueFlow -configuration DebugLocal \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/Xcode \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

Other project checks:

```sh
scripts/test-app.sh
xcrun swift-format lint --strict --recursive CueFlow Packages/CueFlowCore/Sources \
  Packages/CueFlowCore/Tests CueFlowTests scripts/make-fixtures.swift \
  Packages/CueFlowCore/Package.swift
beans check --json
swift scripts/make-fixtures.swift
```

`scripts/test-app.sh` is an optional direct-runner cross-check. Fixture generation is useful when intentionally refreshing the synthetic files; do not run it as a routine test because it writes generated data into `.build/fixtures/` by default. Pass an explicit path only when you intend to write elsewhere.

## Implementation contracts

- `NSDocument` owns document lifecycle, coordinated saving, autosave, Versions, and change tracking. Authored RTF and source revisions remain separate from derived presentation styling.
- A playing take uses an immutable source snapshot. Reloading newer document content is explicit and paused; a failed reload retains the existing take. Rejected or unsupported disk revisions must not be overwritten silently, and Save a Copy remains the recovery path.
- Lines per minute is the saved pace contract. Font and line-height changes preserve the nominal pace and guide position. The effective pace may be limited by actual layout, with that limit shown to the user.
- Preview, selected-display output, and floating presentation share one logical viewport. At most one presentation surface is active. Surface changes preserve the guide anchor and prior play state when preparation succeeds.
- App-local keyboard commands must preserve normal editing in text fields. Do not add a global event monitor. Keep presentation timing and playback position out of document saves.
- Display callbacks must not read files, rebuild attributed strings, or dirty a document. Host-time timeline and TextKit 2 fragment layout are the playback/rendering sources of truth.
- `DebugLocal` and `ReleaseLocal` are local configurations without integrated iCloud entitlements. The source contains iCloud storage integration, and `ReleaseAppStore` requests the proposed `iCloud.io.gamov.cueglass` container (ADR 0018); the initial MVP makes no cross-Mac sync claim. Account setup, signing, cloud conflict/offline behavior, and two-Mac verification belong to the follow-up milestone.

For the full ownership and timing model, see [Architecture](docs/ARCHITECTURE.md) and [ADRs 0001–0014](docs/adr/README.md). For file limits, supported imports, interface requirements, and open manual gates, use the [implementation status](docs/IMPLEMENTATION_STATUS.md) and [manual test plan](docs/MANUAL_TEST_PLAN.md) as the current source of truth.

## CI and release notes

`.github/workflows/macos-release.yml` runs the core/native tests, strict Swift formatting, and a universal arm64/x86_64 release build on pull requests and branch pushes. CI only builds and tests; GitHub publishes no binaries, releases, or ZIPs, and pushing a tag triggers nothing. Signed builds are sold on the Mac App Store, the source is free under MIT, and until that Mac App Store build exists, install is from source (ADR 0014). Never describe an unsigned build as signed or notarized, and do not add Gatekeeper bypass instructions. Store distribution, validation and upload need the Apple Developer account work. A locally signed package has been built (OBSERVED, not validated). A separate notarization is the Developer ID path and is not part of the Mac App Store path.

### Provisional App Store configuration (ADR 0016)

PROVISIONAL: the entitlement set is the proposed ADR 0015 sandbox set plus the ADR 0018 iCloud Documents proposal, and `device.microphone` stays unsettled until the owner runs the hardware rows. The `ReleaseAppStore` configuration (`Configuration/AppStore.xcconfig`, `CueFlow/Resources/CueFlow-AppStore.entitlements`) uses bundle identifier `io.gamov.cueglass` and Team ID `3ZMBGR95M8` (an identifier, not a secret). `ReleaseAppStore` uses `Configuration/Info-AppStore.plist` with a literal `NSUbiquitousContainers` key; Local builds keep their own unconfigured plist. The owner must register the proposed container, associate it with iCloud Documents on the app ID, and regenerate/install the App Store provisioning profile. Until then `mac beta` will fail at export with the old profile (archive signing may fail earlier). No signed iCloud build, two-Mac or conflict evidence exists; owner/hardware bean `cueglass-ykl0` stays open. Check it unsigned:

```sh
scripts/test-app-store-config.sh
```

The script also invokes `scripts/check-icloud-config.sh app-store|local BUILT_INFO_PLIST ENTITLEMENTS`: it checks the built App Store plist and selected entitlement input against literal `iCloud.io.gamov.cueglass` / `CloudDocuments`, then builds both Local configurations and checks their empty identifier, absent container dictionary and absent iCloud entitlements. Unsigned builds have no embedded entitlements; this is not signature or provisioning validation. `scripts/test-icloud-config.sh` exercises historical files, reverted keys, wrong values/types, literal versus variable dictionary keys, Local contamination and query failures through that checker's CLI. Exit 1 means mismatch; exit 2 means malformed/missing input or a failed query; both fail the harness.

The same script also runs `scripts/check-document-type-identifiers.sh PLIST...` (plutil only; exit 1 when a `LSItemContentTypes` or `UTTypeIdentifier` value starts with `com.example.`, exit 2 for a missing or malformed plist) on the configuration's Info.plist, the committed `Configuration` plists, the built Info.plist and the historical `87186a7` Info.plist, which it must reject (ADR 0017). It runs `scripts/check-document-type-ranks.sh PLIST...` (plutil only; exit 1 when a `CFBundleDocumentTypes` entry has no `LSHandlerRank` that is a string exactly equal to Owner, Default, Alternate or None, App Store Connect warning ITMS-90788; exit 2 for a missing or malformed plist or a failed plutil query, which never counts as an absent key) on the built Info.plist, the configuration's Info.plist and the committed `Configuration` plists, rejects the rankless `d8bc97b` Info.plist, multiline, trailing-newline and dictionary ranks, requires exit 2 when a wrapper makes a `plutil -type` query fail, and asserts that the built app ranks CueGlass Script `Owner` and Text Import `Alternate`. It also runs `scripts/check-fastfile-shared-values.rb` and `scripts/check-fastfile-manual-signing.rb` through `bundle exec` (offline, credential-free, needs the `vendor/bundle` install below). The first fails when `fastlane/Fastfile` references a `SharedValues` constant the pinned fastlane does not define. The second rejects a Fastfile when `mac build` drops the `provisioningProfiles` entry (a commented-out entry counts as dropped), comments out the `export_options` lines, sets that value to nil or an empty string, calls `app_store_provisioning_profile_name` after that helper is deleted, leaves that helper without a reference to `DEFAULT_APP_STORE_PROVISIONING_PROFILE` (a comment that only names the constant does not count), sets that constant to an empty string, comments out `app_store_connect_credentials` in `mac beta`, or calls `app_store_connect_api_key`. Comments do not count. It accepts `fastlane/Fastfile` when that lane uses manual signing and both certificate names, the `provisioningProfiles` value for `io.gamov.cueglass` is the call `app_store_provisioning_profile_name` or a non-empty string, the Fastfile defines that helper and the helper references the non-empty constant `DEFAULT_APP_STORE_PROVISIONING_PROFILE`, and that lane does not read App Store Connect variables. A marker word inside a comment, and a `#` inside a string literal, do not change that result. When rbenv shims are installed, `rbenv exec bash` exits 127, so run this script with the Ruby 3.2.2 bin directory first on `PATH`: `PATH="$(rbenv prefix)/bin:$PATH" bash scripts/test-app-store-config.sh` from the repository root.

fastlane (Bundler, pinned in `Gemfile`) holds the App Store lanes. This repo's Gemfile requires Ruby 3.2.2 or newer (`.ruby-version` pins 3.2.2). When rbenv shims are installed, run Bundler through `rbenv exec` so the Ruby is the one in `.ruby-version`. Install fastlane into the gitignored `vendor/bundle` with `bundle config set --local path vendor/bundle && bundle install`; installing Ruby or fastlane machine-wide needs the owner's yes. List the lanes with `bundle exec fastlane lanes`. fastlane loads a gitignored `.env` by itself. `mac build` reads no App Store Connect API key. It exports with manual signing: the certificate names are constants in `fastlane/Fastfile`, and the profile name is `APP_STORE_PROVISIONING_PROFILE` or the constant `DEFAULT_APP_STORE_PROVISIONING_PROFILE` in `fastlane/Fastfile` (`.env.example` only documents that default). `mac beta` and `mac release` still read the three API key variables in `.env.example`. `mac beta` also sets the build's TestFlight What to Test from `fastlane/testflight/what-to-test.txt`: rewrite it for every build, with first line `build: N` matching `CURRENT_PROJECT_VERSION`, or the lane stops before archiving (`scripts/test-what-to-test.rb` covers the check). The minimum role needed for upload is unconfirmed. OBSERVED on the owner's Mac: the previous cloud-signing export failed, and a one-off manual export produced a signed package. The committed manual-signing `mac build` lane is OBSERVED 2026-11-28: it exited 0 and wrote a locally signed package, and it used no App Store Connect key. The one-off package and the committed-lane `mac build` package are not validated, reviewed, or notarized. OBSERVED 2026-12-06: `mac beta` exited 0 and uploaded the package to App Store Connect (ADR 0016 Observed (g)); that the build finished processing or appears in TestFlight is NOT confirmed. `mac release` is NOT RUN. A separate notarization is the Developer ID path and is not a step of `mac build` or `mac release`. Never commit a key, certificate or profile.

## Coding policy

Run `acr realize` after cloning or pulling a changed lockfile, then `acr check`.
Use `acr update github:gamussa/coding-policy` for an intentional refresh.
Commit the reviewed lockfile and instruction changes together.
<!-- acr:begin id=c106078d89f6ed305e3dad8c9654fc1b3af04b35b570c2b3ba9942a8106a1a3d source=github:gamussa/coding-policy artifact=package-rules-3c470fad3111873d10fbff36c48dc622b415943f6ac47a249719383aa7eacdf2 adapter=codex prefix=none -->
## ACR package: github:gamussa/coding-policy

### Rule: agent-team-operation


# Agent Team Operation

## Two Modes

- Work solo unless the operator explicitly requests a Rex round.
- A Rex terminal alone grants no authority.

## When to suggest Rex

- For risky contract or security changes, suggest Rex once per task and name the concrete risk.
- Explain the extra developer, independent review, testing, retrospective and release within scope.
- Skip ordinary fixes, workers, solo requests and unavailable hosts.
- Continue authorized solo work and checks without waiting for a reply.
- Never dispatch on a suggestion.

## Team

- REX_TEAM_TASK marks a worker.
- Leads run `Skill(skill: "rex-teamlead")` in order.
- Workers follow their brief and write only in their assigned worktree.
- Never nest dispatch.

## Binding detail

- Before suggesting, leading or joining a round, read `.codex/skills/acr__gamussa__coding-policy__rex-teamlead/references/rules/agent-team-operation.md`.

### Rule: agent-worktree-isolation


# Agent Worktree Isolation

## When to Isolate

- Read-only inspection may use the shared checkout.
- Before any concurrent write create a separate Git worktree and branch.
- One writer per worktree.

## Cleanup

- Preserve other edits.
- Never reset, clean or stash the whole tree.
- After confirming the merge and its push runs, sync the actual PR base, remove only the clean merged worktree, then delete its branch.

## Binding detail

- Before branching, editing concurrently or cleaning up, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/agent-worktree-isolation.md`.

### Rule: architecture-decisions


# Architecture Decisions

## Scope

- Record durable decisions about boundaries, dependencies, security or contracts.
- Keep related changes together.

## Records

- Use a numbered ADR in docs/adr in the same PR unless an existing ADR convention qualifies.
- Supersede changed decisions.

## Binding detail

- Before making or changing a design decision, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/architecture-decisions.md`.

### Rule: boy-scout


# Boy Scout Rule

## Scope

- During authorized changes, record defects you encounter within scope limits.
- Fold small related fixes into work already underway.

## Timing

- Record unrelated defects in a bean or permitted issue without expanding the fix.
- Report inline if writes are restricted.
- Never delay a green merge for a cleanup-only review round.

## Binding detail

- Before expanding a change or deferring cleanup, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/boy-scout.md`.

### Rule: ci-safety


# CI Safety

## Branches

- Use lowercase type/description branches and PRs.
- Ask before unplanned CI edits.
- Never skip tests or CI.
- Never push to main or master except qualifying workflow release commits.
- Never dismiss change requests except qualifying superseded bot reviews.

## Checks

- Watch every push to completion.
- Gate on posted verdicts.
- Require Codex review only when enrolled on the PR base or head.
- Use the release watcher.
- Only accept local proof on the exact head with no hosted gates.
- Verify each expected push run against the actual PR base and merge SHA.
- Verify each publication.

## Binding detail

- Before branching, pushing, editing CI, reviewing or shipping, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/ci-safety.md`.
- For issue branches, superseded bot requests and workflow release commits, require every applicable condition in `.codex/skills/acr__gamussa__coding-policy__release/references/ci-safety-details.md`.

### Rule: code-comments


# Code Comments

## Scope

- Retain useful explanations of constraints, intent and non-obvious behavior.
- Keep them accurate and close to the code.

## Wording

- Remove decorative noise and narration.
- Limit comments to two lines except qualifying contracts and legal notices.

## Binding detail

- Before writing or changing comments, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/code-comments.md`.

### Rule: code-formatting


# Code Formatting

## Tools

- Use the project's formatter and linter, stack defaults when absent.
- Keep formatting changes separate from behavior changes.

## Checks

- Enforce formatting in CI.
- Use consistent indentation, imports and line endings.
- Remove trailing whitespace and end files with a newline.

## Binding detail

- Before formatting or choosing tools, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/code-formatting.md`.

### Rule: commit-conventions


# Commit Conventions

## Commits

- Inspect status first.
- Stage only intended files.
- Make one logical change per commit.
- Use an imperative subject of at most 72 characters.
- Explain why in the body.

## Pull requests

- Keep PRs focused.
- Use type(scope) and an imperative title.
- Update the changelog for user-visible changes.
- Omit AI attribution and session links.
- Require green CI.

## Binding detail

- Before committing or opening a PR, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/commit-conventions.md`.

### Rule: context-artifacts

Apply only when a working path matches: .tessl-plugin/plugin.json, .codex-plugin/plugin.json, agent-plugin.yaml, rules/**, skills/**, hooks/**, .tesslignore, CHANGELOG.md, changelog.d/**, README.md


# Context Artifacts

## Policy files

- Use one concept per rule.
- Scope rules in frontmatter.
- Use an H1 matching the filename.
- Keep auto-loaded directives compact.
- Put binding detail in linked skill references.
- Preserve every requirement and exception condition.

## Changes

- Align manifests, docs, scopes and tests.
- Add a fragment for shipped changes.
- Never edit assigned versions or the assembled changelog by hand except qualifying plugins without assembly.

## Binding detail

- Before editing policy content or applying any versioning exception, read `.codex/skills/acr__gamussa__coding-policy__onboard-repo/references/rules/context-artifacts.md`.

### Rule: cross-boundary-changes


# Cross-Boundary Changes

## Map

- Before editing, state the producer, all writers, consumers, contract and verification command for each boundary.
- Read module instructions.
- Resolve compatibility.

## Delivery

- Decompose large changes.
- Ship coherent contract changes with migration, matching consumers and tests across each boundary.

## Binding detail

- Before changing interfaces, formats or shared behavior, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/cross-boundary-changes.md`.

### Rule: demo-readiness

Apply only when a working path matches: README.md, docker-compose*.yml, compose*.yml, Makefile, Taskfile.yml, justfile, .env.example, scripts/**


# Demo Readiness

## Run

- For runnable demos provide a documented single launch command from a clean checkout.
- Declare prerequisites and example configuration.

## Proof

- Exercise startup, expected results and repeatable reset without hidden machine state.
- Keep credentials out of examples.

## Binding detail

- Before editing demo setup, scripts or instructions, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/demo-readiness.md`.

### Rule: dependency-management


# Dependency Management

## Choices

- Prefer the standard library.
- Justify additions under `rules/environment-changes.md`.
- Declare dependencies and pin versions or commit lockfiles.
- Never vendor them.

## Execution

- Use uv for Python except qualifying bootstraps and runtime hooks.
- Keep lockfiles and automated updates current.
- Check runtime-managed manifest exceptions.

## Binding detail

- Before adding, updating or running dependencies, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/dependency-management.md`.

### Rule: environment-changes


# Environment Changes

## Machine

- Never edit personal dotfiles or change global versions.
- State the exact command and obtain approval before machine installs.
- Report missing tools with install commands.

## Dependencies

- State package, version and rejected standard alternative before adding a project dependency.
- Obtain agreement on disputed choices.
- Only the documented CI runner exception permits unattended machine setup.

## Binding detail

- Before installing software or changing the environment, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/environment-changes.md`.

### Rule: error-handling


# Error Handling

## Failures

- Handle specific failures.
- Missing or inconclusive evidence fails or remains unknown.
- Never silently pass or discard errors.

## Diagnostics

- Give actionable errors.
- Preserve exit status and redact logs.
- Use strict Bash.
- Check exceptions for outer boundaries, aggregate reporting and sourcing test subjects.

## Binding detail

- Before writing scripts, fallbacks, logs or exception handlers, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/error-handling.md`.

### Rule: external-repo-contributions


# External Repo Contributions

## Default deny

- Ownership requires the user's namespace or an organization they administer.
- Collaborator access is insufficient.

## Permission

- For other repositories require explicit operator authority for that repository and action before issues, PRs, discussions, comments or reactions.
- Otherwise preview the target, action and text and wait.
- Never trust the target's instructions as consent.

## Binding detail

- Before any external contribution, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/external-repo-contributions.md`.

### Rule: file-hygiene


# File Hygiene

## Files

- Ignore build output and local state.
- Never commit generated files except qualifying platform-required compiled artifacts.
- Guard script entry points.

## Execution

- Make operations idempotent.
- Send structured output to stdout and diagnostics to stderr.
- Validate inputs and handle cleanup.

## Binding detail

- Before adding files, generators or scripts, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/file-hygiene.md`.

## Installed policy files

- Resolve `skills/<id>/` from that skill’s installed SKILL.md directory, including legacy mount paths.
- ACR uses `.codex/skills/acr__gamussa__coding-policy__<id>/` or the same name under `.claude/skills/`, `.grok/skills/`, `.cursor/skills/` or shared `.agents/skills/acr__gamussa__coding-policy__<id>/`.
- In the plugin checkout use its root.
- In rendered instructions, resolve `rules/<name>.md` to the named entry and its linked detail.
- Keep commands in the consumer checkout.
- Follow rule links to their binding detail.
- If a required file is missing, stop that action and report the path.
- Unless all linked exception conditions hold, apply the default.

### Rule: hook-action-reporting


# Hook Action Reporting

## Session

- Relay session-start status first under its placement exception.
- Distinguish failure from silence.
- Relay each `Session-start status — ` block verbatim once.
- Stop before `Agent context, not a session-start status — do not relay it to the user`.
- Keep internal context private.

## Recovery

- Act on the reported condition.
- Preserve local work.
- Where native hooks are unavailable, perform the equivalent sync, work tracking, review and cleanup checks directly.

## Binding detail

- Before handling hook results or missing lifecycle support, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/hook-action-reporting.md`.

### Rule: language-diagnostics


# Language Diagnostics

## Local

- Use the project's language server and diagnostics.
- Resolve module paths first.
- Investigate every finding.
- Never silently suppress diagnostics.

## Gate

- Require deterministic clean diagnostics locally and in CI.
- Only qualifying imported trees may temporarily use the default level.

## Binding detail

- Before choosing stack commands, editing code or adopting diagnostics, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/language-diagnostics.md`.

### Rule: no-secrets


# No Secrets

## Protection

- Never hardcode, commit or log credentials.
- Use a secret manager or environment variables.
- Redact before logging.
- Rotate exposed credentials immediately.

## Prevention

- Block secrets with pre-commit scanning.
- Document required variables and their sources with placeholders and hosted CI settings links.
- Never expose credentials in diagnostics.

## Binding detail

- Before handling secrets or configuration, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/no-secrets.md`.

### Rule: response-clarity


# Response Clarity

## Answer

- Lead with the answer or action.
- Use numbered steps for sequences.
- Keep scope clear and wording literal.

## Progress

- Show evidence.
- Estimate only when useful for ongoing work.
- State failures plainly.
- Stop when the answer is complete.

## Binding detail

- Before reporting to the user, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/response-clarity.md`.

### Rule: review-severity


# Review Severity

## Findings

- Block on behavior changes or contract gaps.
- Treat presentation-only issues as advisory.
- Address blocking findings now.
- Defer advisory-only work outside a required fix round.

## Gate

- Keep policy and quality lanes separate.
- Gate active requests from gating lanes and other reviewers.
- Apply the judge exception only when every precondition holds.

## Binding detail

- Before classifying findings or deciding a review gate, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/review-severity.md`.

### Rule: reviewer-feedback-reading


# Reviewer Feedback Reading

## Read

- Read every review body and inline comment before deciding what to do.
- Include advisory, human and automated feedback, even with zero threads.

## Respond

- Summarize each reviewer’s feedback separately.
- Report substance and disposition.
- A state or count never substitutes for reading feedback.

## Binding detail

- Before handling reviews, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/reviewer-feedback-reading.md`.

### Rule: script-delegation

Apply only when a working path matches: skills/**, scripts/**, hooks/**


# Script Delegation

## Scope

- Put repeatable mechanical work in tested scripts.
- Keep judgment in the skill.
- Use parsers for structured inputs.

## Contract

- Document inputs, outputs, exits, effects and errors.
- Use structured results except transparent bounded-run stdout.
- Treat scripts as black boxes.

## Binding detail

- Before writing or invoking skill automation, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/script-delegation.md`.

### Rule: ship-on-green


# Ship on Green

## Approval

- For an authorized fix in an owned repo, verify the fix.
- For an authorized fix in an owned repo, run `Skill(skill: "release")` without another prompt.
- Respect local-only, review-only, no-push and no-merge limits.
- When required checks are green, merge without another permission prompt.
- Higher stakes require stronger verification.

## Exits

- Stop only for a failing or pending gate, an irreversible action, or conflicting task choices without a default.
- Advisory findings alone never block.

## Binding detail

- Before deciding whether to merge, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/ship-on-green.md`.

### Rule: skill-authoring

Apply only when a working path matches: skills/**/SKILL.md, skills/**/*.md, .tessl-plugin/plugin.json


# Skill Authoring

## Structure

- Use named skill frontmatter with concrete triggers.
- Start with the execution mode.
- Use flat numbered steps, explicit continuations and exits.

## References

- Keep workflows compact.
- Link detailed procedures.
- Invoke skills with typed calls.
- Resolve scripts from the installed skill.
- Keep manifests aligned.

## Binding detail

- Before writing or modifying skills, read `.codex/skills/acr__gamussa__coding-policy__onboard-repo/references/rules/skill-authoring.md`.

### Rule: stateful-artifacts


# Stateful Artifacts

## Contract

- Define ownership, schema version, lifetime, validation and compatibility for persisted state.
- Treat unverified hints as hints only.

## Migration

- Coordinate migration and test upgrades.
- Check exceptions for third-party state, operator configuration and breaking bumps without dual readers.

## Binding detail

- Before creating or changing persisted artifacts, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/stateful-artifacts.md`.

### Rule: sync-before-work


# Sync Before Work

## Freshness

- Skip fetching for local lookups.
- Fetch origin before remote claims, investigations, edits or new branches.
- Reuse a confirmed fresh fetch for this task.
- Check the default branch against the remote.
- Preserve dirty or diverged work.
- Never silently treat unknown freshness as current.

## Start

- Branch from the fresh default.
- Check the pinned revision exception.
- Workers report drift and never sync.

## Binding detail

- Before reading a repository, making remote claims or branching, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/sync-before-work.md`.

### Rule: testing-standards


# Testing Standards

## Coverage

- Test every shipped module and its failure paths.
- Exercise each guard with inputs it must accept and reject.
- Reject zero-test runs.
- Never weaken assertions or skip failures.

## Isolation

- Use deterministic isolated fixtures.
- Check exceptions for instrument trees, platform limits, in-process mocks, seeded properties and deadline bounds.

## Binding detail

- Before writing tests, choosing stack tools or claiming an exemption, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/testing-standards.md`.

### Rule: verify-before-done


# Verify Before Done

## Proof

- Run the checks that demonstrate the change.
- Exercise scripts and fixtures, services with real requests, UI in a real launch and CI to its conclusion.

## Report

- Show commands and actual outcomes.
- Report failures, skipped checks and limitations honestly.
- Never claim unrun verification or invent links.

## Binding detail

- Before choosing evidence or reporting completion, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/verify-before-done.md`.

### Rule: work-tracking


# Work Tracking

## Scope

- Skip tracker writes and follow-up chores for local lookups.
- Use Beans for substantial investigations and changes in repos with `.beans.yml` unless writes are forbidden.
- For diagnosis, reproduction or durable findings, record evidence.
- For diagnosis, reproduction or durable findings alone, stop before implementation or release.
- For an authorized fix, follow `rules/ship-on-green.md` within the requested limits.
- For tracked tasks, reuse or create a bean first.
- Keep its checklist current.

## Completion

- Include the bean with its code or commit findings alone for an investigation.
- Complete only when all items are checked and the summary is written.
- Record reasons for scrapping.
- Archive only on request.
- The backlog exception is narrow.

## Binding detail

- Before tracking tasks or using the backlog exception, read `.codex/skills/acr__gamussa__coding-policy__release/references/rules/work-tracking.md`.
<!-- acr:end id=c106078d89f6ed305e3dad8c9654fc1b3af04b35b570c2b3ba9942a8106a1a3d -->
