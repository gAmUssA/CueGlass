---
# cueglass-nnff
title: CI step for the ReleaseAppStore configuration check
status: scrapped
type: task
priority: low
created_at: 2026-11-03T17:47:26Z
updated_at: 2026-12-09T00:38:54Z
parent: cueglass-gzi5
---

Wire scripts/test-app-store-config.sh into .github/workflows/macos-release.yml as a CI-scoped change. It builds ReleaseAppStore unsigned and asserts bundle id, the three provisional entitlement keys, hardened runtime and Info.plist keys (ADR 0016), and runs scripts/check-fastfile-shared-values.rb and scripts/check-fastfile-manual-signing.rb through bundle exec, which needs the project-local vendor/bundle (bundle install) on the runner. The manual-signing check strips whole-line and trailing # comments that sit outside string literals before it checks the build, beta, and release lanes, so comments do not count. It rejects a mac build lane that drops the provisioningProfiles entry, including a commented-out entry or commented-out export_options lines, sets that value to nil or empty, deletes def app_store_provisioning_profile_name, leaves that helper without a reference to DEFAULT_APP_STORE_PROVISIONING_PROFILE, sets that constant to an empty string, comments out app_store_connect_credentials in mac beta, or calls app_store_connect_api_key. It accepts the real Fastfile when that value is the helper call or a non-empty string, the helper is defined and references the non-empty constant, and a marker word inside a comment is not treated as a read of App Store Connect variables. Known gap: the check does not verify that app_store_connect_credentials comes before build in mac beta and mac release. Not wired in this change because workflow edits need their own CI-scoped PR.

- [ ] Add the workflow step in a PR scoped as a CI change
- [ ] Confirm the step runs green in Actions

## Reasons for Scrapping

Duplicate of cueglass-83mm, which covers the same CI step plus bundle install. The detail was copied there.
