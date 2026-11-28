#!/bin/bash
set -euo pipefail
# PROVISIONAL check of the ReleaseAppStore configuration (ADR 0016; entitlements from proposed ADR 0015).
# Builds the configuration unsigned, then asserts bundle id, entitlement keys, hardened runtime and Info.plist keys.
# An unsigned build embeds no entitlements, so the entitlements file is read from CODE_SIGN_ENTITLEMENTS.
# Also checks that fastlane/Fastfile references only SharedValues constants fastlane defines,
# and that the mac build lane exports with manual signing, names a profile,
# and does not read App Store Connect variables.
# Signing and App Store validation are NOT checked here (owner-only). A separate notarization is not a step of this check.
EXPECTED_BUNDLE_ID="io.gamov.cueglass"
EXPECTED_KEYS=$'com.apple.security.app-sandbox\ncom.apple.security.device.audio-input\ncom.apple.security.files.user-selected.read-write'

fail() {
  echo "FAIL: $*" >&2
  return 1
}

# Succeeds only when the entitlements file holds exactly the three expected keys, each true.
check_entitlements() {
  local file="$1" keys key value
  [[ -f "$file" ]] || { fail "entitlements file not found: $file — check CODE_SIGN_ENTITLEMENTS in Configuration/AppStore.xcconfig"; return 1; }
  keys="$(plutil -p "$file" | sed -n 's/^  "\(.*\)" => .*/\1/p' | sort)" \
    || { fail "cannot read $file as a property list"; return 1; }
  if [[ "$keys" != "$EXPECTED_KEYS" ]]; then
    fail "entitlement keys in $file differ from the expected three (get-task-allow and extras are rejected). Got:"$'\n'"$keys"
    return 1
  fi
  while IFS= read -r key; do
    value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$file")"
    [[ "$value" == "true" ]] || { fail "$key is $value, expected true"; return 1; }
  done <<<"$EXPECTED_KEYS"
}

setting() {
  # Reads one build setting from the captured -showBuildSettings output.
  local name="$1" line
  line="$(grep -E "^ +${name} = " <<<"$SETTINGS" | head -n 1)" || { fail "build setting $name is not set"; return 1; }
  echo "${line#*= }"
}

expect_equal() {
  [[ "$2" == "$3" ]] || { fail "$1: expected '$3', got '$2'"; return 1; }
}

negative_cases() {
  local dir="$1" good="$2" bad
  mkdir -p "$dir"
  cp "$good" "$dir/extra.entitlements"
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.network.client bool true" "$dir/extra.entitlements"
  cp "$good" "$dir/taskallow.entitlements"
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.get-task-allow bool true" "$dir/taskallow.entitlements"
  cp "$good" "$dir/missing.entitlements"
  /usr/libexec/PlistBuddy -c "Delete :com.apple.security.device.audio-input" "$dir/missing.entitlements"
  for bad in extra taskallow missing; do
    if check_entitlements "$dir/$bad.entitlements" 2>/dev/null; then
      fail "negative case '$bad' was accepted; the entitlement check is broken"
      return 1
    fi
    echo "ok: rejected $bad entitlements"
  done
}

# The Fastfile must reference only SharedValues constants the installed fastlane defines (offline, project-local bundle).
check_fastfile_shared_values() {
  local repo_root="$1" dir="$2" bad="$2/undefined-constant.Fastfile"
  bundle exec ruby scripts/check-fastfile-shared-values.rb "$repo_root/fastlane/Fastfile" \
    || { fail "fastlane/Fastfile references an undefined SharedValues constant — run bundle install into vendor/bundle if fastlane is missing"; return 1; }
  mkdir -p "$dir"
  echo 'pkg = lane_context[SharedValues::PKG_FILE_PATH]' >"$bad"
  if bundle exec ruby scripts/check-fastfile-shared-values.rb "$bad" 2>/dev/null; then
    fail "negative case 'undefined SharedValues constant' was accepted; the Fastfile check is broken"
    return 1
  fi
  echo "ok: rejected undefined SharedValues constant"
}

# Exit 1 counts only when stderr names the missing or invalid element.
# A syntax error in the checker also exits 1 and must not satisfy a rejecting case.
reject_manual_signing_copy() {
  local dir="$1" label="$2" file="$3" reason="$4"
  local err rc
  err="$dir/${label}.err"
  echo "check: ${label} (expect rejection naming: ${reason})"
  rc=0
  bundle exec ruby scripts/check-fastfile-manual-signing.rb "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    fail "negative case '${label}' was accepted; the manual signing check is broken"
    return 1
  fi
  if [[ "$rc" -ne 1 ]]; then
    fail "manual signing check exited ${rc} on '${label}' — expected 1 (${reason})"
    return 1
  fi
  if ! grep -F -q -- "$reason" "$err"; then
    fail "negative case '${label}' exited 1 but stderr does not name '${reason}'"
    return 1
  fi
  echo "ok: rejected ${label}"
}

write_manual_signing_copies() {
  local real="$1" dir="$2" rc
  rc=0
  ruby - "$real" "$dir" <<'RUBY' || rc=$?
real_path, dir = ARGV
real = File.read(real_path)
needle = "APP_STORE_BUNDLE_IDENTIFIER => app_store_provisioning_profile_name"
unless real.include?(needle)
  warn "mutation needle missing from #{real_path} — the profile value is no longer the helper call"
  exit 2
end
File.write(File.join(dir, "nil-profile.Fastfile"), real.sub(needle, "APP_STORE_BUNDLE_IDENTIFIER => nil"))
File.write(File.join(dir, "empty-profile.Fastfile"), real.sub(needle, 'APP_STORE_BUNDLE_IDENTIFIER => ""'))
File.write(
  File.join(dir, "string-profile.Fastfile"),
  real.sub(needle, 'APP_STORE_BUNDLE_IDENTIFIER => "CueGlass Mac App Store"')
)
helper = /^def app_store_provisioning_profile_name\b.*?^end\n/m
unless real.match?(helper)
  warn "could not find def app_store_provisioning_profile_name to delete"
  exit 2
end
File.write(File.join(dir, "no-helper.Fastfile"), real.sub(helper, ""))
anchor = "    )\n  end\n\n  desc \"Build, then upload the package to TestFlight\""
insert = "    )\n    app_store_connect_api_key(key_id: ENV[\"X\"], issuer_id: \"i\", key_filepath: \"/tmp/k.p8\")\n  end\n\n  desc \"Build, then upload the package to TestFlight\""
unless real.include?(anchor)
  warn "could not find the build lane end to insert app_store_connect_api_key"
  exit 2
end
File.write(File.join(dir, "api-key.Fastfile"), real.sub(anchor, insert))
RUBY
  if [[ "$rc" -ne 0 ]]; then
    fail "could not build the negative Fastfile copies under ${dir} (ruby exited ${rc})"
    return 1
  fi
}

# The mac build lane must export with manual signing and must not read the API key.
# Reject missing, nil, and empty profile values, a deleted profile helper, an API
# key call on the build lane, and the pre-change Fastfile. Then accept the real one.
check_fastfile_manual_signing() {
  local repo_root="$1" dir="$2" real bad hist rc err copy
  real="$repo_root/fastlane/Fastfile"
  mkdir -p "$dir"
  if ! grep -q 'provisioningProfiles' "$real"; then
    err="$dir/real-no-profiles.err"
    rc=0
    bundle exec ruby scripts/check-fastfile-manual-signing.rb "$real" >"$dir/real-no-profiles.out" 2>"$err" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
      fail "the real Fastfile has no provisioningProfiles entry, and the checker accepted it"
      return 1
    fi
    if ! grep -F -q 'provisioningProfiles' "$err"; then
      fail "the real Fastfile has no provisioningProfiles entry; the checker exited ${rc} but stderr does not name provisioningProfiles"
      return 1
    fi
    fail "the real Fastfile has no provisioningProfiles entry; the checker's own rejection is the result"
    return 1
  fi
  bad="$dir/no-profiles.Fastfile"
  grep -v 'provisioningProfiles' "$real" >"$bad"
  if cmp -s "$real" "$bad"; then
    fail "could not remove the provisioningProfiles entry — the negative Fastfile matches the real one"
    return 1
  fi
  reject_manual_signing_copy "$dir" "no-profiles" "$bad" "no provisioningProfiles entry"
  write_manual_signing_copies "$real" "$dir"
  for copy in nil-profile empty-profile no-helper api-key string-profile; do
    if cmp -s "$real" "$dir/${copy}.Fastfile"; then
      fail "could not build ${copy} — the copy matches the real Fastfile"
      return 1
    fi
  done
  reject_manual_signing_copy "$dir" "nil-profile" "$dir/nil-profile.Fastfile" "provisioningProfiles value for io.gamov.cueglass is nil"
  reject_manual_signing_copy "$dir" "empty-profile" "$dir/empty-profile.Fastfile" "provisioningProfiles value for io.gamov.cueglass is empty"
  reject_manual_signing_copy "$dir" "no-helper" "$dir/no-helper.Fastfile" "no top-level def app_store_provisioning_profile_name"
  reject_manual_signing_copy "$dir" "api-key" "$dir/api-key.Fastfile" "app_store_connect_api_key"
  echo "check: string-profile (expect acceptance of a non-empty string literal)"
  bundle exec ruby scripts/check-fastfile-manual-signing.rb "$dir/string-profile.Fastfile" \
    || { fail "a non-empty provisioningProfiles string literal was rejected"; return 1; }
  echo "ok: accepted a non-empty provisioningProfiles string literal"
  hist="$dir/historical-7d4bb73.Fastfile"
  rc=0
  git show 7d4bb73e706b4898d3cf526ed0f01eb5bc3050ee:fastlane/Fastfile >"$hist" || rc=$?
  if [[ "$rc" -ne 0 || ! -s "$hist" ]]; then
    fail "commit 7d4bb73e706b4898d3cf526ed0f01eb5bc3050ee is not reachable from this worktree (git show exited ${rc}). Fetch that commit in this worktree and rerun. The historical Fastfile is the pre-change mac build lane and must be rejected, not skipped."
    return 1
  fi
  reject_manual_signing_copy "$dir" "historical-7d4bb73" "$hist" "no provisioningProfiles entry"
  if ! grep -F -q -- "xcargs" "$dir/historical-7d4bb73.err"; then
    fail "historical Fastfile was rejected without naming xcargs — expected the pre-change build lane's authentication xcargs"
    return 1
  fi
  echo "check: real Fastfile build lane (expect acceptance)"
  bundle exec ruby scripts/check-fastfile-manual-signing.rb "$real" \
    || { fail "fastlane/Fastfile build lane is missing manual signing export options — see scripts/check-fastfile-manual-signing.rb"; return 1; }
}

main() {
  local repo_root products app entitlements plist
  repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  cd "$repo_root"
  pwd
  SETTINGS="$(xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration ReleaseAppStore \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/AppStore -showBuildSettings)"
  expect_equal "PRODUCT_BUNDLE_IDENTIFIER" "$(setting PRODUCT_BUNDLE_IDENTIFIER)" "$EXPECTED_BUNDLE_ID"
  expect_equal "ENABLE_HARDENED_RUNTIME" "$(setting ENABLE_HARDENED_RUNTIME)" "YES"
  expect_equal "CODE_SIGN_INJECT_BASE_ENTITLEMENTS" "$(setting CODE_SIGN_INJECT_BASE_ENTITLEMENTS)" "NO"
  expect_equal "CODE_SIGN_ENTITLEMENTS" "$(setting CODE_SIGN_ENTITLEMENTS)" "CueFlow/Resources/CueFlow-AppStore.entitlements"
  entitlements="$repo_root/$(setting CODE_SIGN_ENTITLEMENTS)"
  check_entitlements "$entitlements"
  echo "ok: entitlements are exactly the three provisional keys"
  negative_cases "$repo_root/.build/app-store-config-negative" "$entitlements"
  check_fastfile_shared_values "$repo_root" "$repo_root/.build/app-store-config-negative"
  check_fastfile_manual_signing "$repo_root" "$repo_root/.build/app-store-config-negative"

  xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration ReleaseAppStore \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/AppStore \
    CODE_SIGNING_ALLOWED=NO build >/dev/null
  products="$repo_root/.build/AppStore/Build/Products/ReleaseAppStore"
  app="$products/CueGlass.app"
  plist="$app/Contents/Info.plist"
  expect_equal "CFBundleIdentifier" "$(plutil -extract CFBundleIdentifier raw "$plist")" "$EXPECTED_BUNDLE_ID"
  expect_equal "LSApplicationCategoryType" "$(plutil -extract LSApplicationCategoryType raw "$plist")" "public.app-category.productivity"
  expect_equal "ITSAppUsesNonExemptEncryption" "$(plutil -extract ITSAppUsesNonExemptEncryption raw "$plist")" "false"
  plutil -extract NSMicrophoneUsageDescription raw "$plist" >/dev/null \
    || { fail "NSMicrophoneUsageDescription is missing from the built Info.plist"; return 1; }
  echo "PASS: ReleaseAppStore configuration (unsigned build; signing and App Store validation NOT RUN)"
}
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
