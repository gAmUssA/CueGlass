#!/bin/bash
set -euo pipefail
# PROVISIONAL check of the ReleaseAppStore configuration (ADR 0016; entitlements from proposed ADRs 0015 and 0018).
# Builds the configuration unsigned, then asserts bundle id, entitlement keys, hardened runtime and Info.plist keys.
# An unsigned build embeds no entitlements, so the entitlements file is read from CODE_SIGN_ENTITLEMENTS.
# Also checks that fastlane/Fastfile references only SharedValues constants fastlane defines,
# and that the mac build lane exports with manual signing, names a profile,
# and does not read App Store Connect variables. Comments do not count.
# Also checks that no document type identifier starts with com.example. (App Store Connect error 90847, ADR 0017)
# in the INFOPLIST_FILE the configuration reads, the committed Configuration plists and the built Info.plist,
# and that the built app declares io.gamov.cueglass.script for the .cueflow extension.
# Also checks that every document type in the built Info.plist, the INFOPLIST_FILE and the committed
# Configuration plists carries LSHandlerRank (App Store Connect warning ITMS-90788), and that the built
# app ranks CueGlass Script as Owner and Text Import as Alternate.
# Signing and App Store validation are NOT checked here (owner-only). A separate notarization is not a step of this check.
EXPECTED_BUNDLE_ID="io.gamov.cueglass"
EXPECTED_DOCUMENT_TYPE="io.gamov.cueglass.script"
DOCUMENT_TYPE_CHECK="scripts/check-document-type-identifiers.sh"
DOCUMENT_RANK_CHECK="scripts/check-document-type-ranks.sh"
# The last commit whose Info.plist used the placeholder com.example.cueflow.script (both key paths).
HISTORICAL_INFO_PLIST_COMMIT="87186a7e3d0b036053d94c7832a480fb7d430ea9"
# The last commit whose Info.plist had no LSHandlerRank on either document type (ITMS-90788).
HISTORICAL_RANKLESS_INFO_PLIST_COMMIT="d8bc97bb7c8beccf51ea8ad6d74a195ac08f6422"
EXPECTED_BOOLEAN_KEYS=$'com.apple.security.app-sandbox\ncom.apple.security.device.audio-input\ncom.apple.security.files.user-selected.read-write'

EXPECTED_KEYS=$(printf '%s\n' "$EXPECTED_BOOLEAN_KEYS" com.apple.developer.icloud-container-identifiers \
  com.apple.developer.ubiquity-container-identifiers com.apple.developer.icloud-services | sort)

fail() {
  echo "FAIL: $*" >&2
  return 1
}

# Requires exactly the six proposed keys; sandbox values are true. The iCloud checker validates the arrays.
check_entitlements() {
  local file="$1" keys key value
  [[ -f "$file" ]] || { fail "entitlements file not found: $file — check CODE_SIGN_ENTITLEMENTS in Configuration/AppStore.xcconfig"; return 1; }
  keys="$(plutil -p "$file" | sed -n 's/^  "\(.*\)" => .*/\1/p' | sort)" \
    || { fail "cannot read $file as a property list"; return 1; }
  if [[ "$keys" != "$EXPECTED_KEYS" ]]; then
    fail "entitlement keys in $file differ from the expected six (get-task-allow and extras are rejected). Got:"$'\n'"$keys"
    return 1
  fi
  while IFS= read -r key; do
    value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$file")"
    [[ "$value" == "true" ]] || { fail "$key is $value, expected true"; return 1; }
  done <<<"$EXPECTED_BOOLEAN_KEYS"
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

# Failure names this case and the checker's own stderr. The string-profile copy
# is the real Fastfile with only the profile value changed, so another mutation
# of that file fails here; the reason is the checker's text, not this label.
accept_manual_signing_copy() {
  local dir="$1" label="$2" file="$3"
  local err rc
  err="$dir/${label}.err"
  echo "check: ${label} (expect acceptance)"
  rc=0
  bundle exec ruby scripts/check-fastfile-manual-signing.rb "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    fail "accept case '${label}' failed (exit ${rc}): $(<"$err")"
    return 1
  fi
  echo "ok: accepted ${label}"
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

def comment_export_options(source)
  lines = source.lines
  start = lines.index { |line| line.include?("export_options:") }
  unless start
    warn "could not find export_options to comment out"
    exit 2
  end
  finish = (start + 1...lines.length).find { |index| lines[index].match?(/^\s*\}\s*$/) }
  unless finish
    warn "could not find the export_options closing brace"
    exit 2
  end
  (start..finish).each { |index| lines[index] = lines[index].sub(/^(\s*)/, "\\1# ") }
  commented = lines.join
  if commented.lines.any? { |line| line.include?("signingStyle") && !line.lstrip.start_with?("#") }
    warn "commented export_options still has a live signingStyle line"
    exit 2
  end
  commented
end

File.write(File.join(dir, "comment-export-options.Fastfile"), comment_export_options(real))

profile_line = real.lines.find { |line| line.include?("provisioningProfiles") }
unless profile_line
  warn "could not find the provisioningProfiles line to comment out"
  exit 2
end
File.write(
  File.join(dir, "comment-profiles.Fastfile"),
  real.sub(profile_line, profile_line.sub(/^(\s*)/, "\\1# "))
)

beta_credentials = /^(\s*)app_store_connect_credentials\s*$/
unless real.match?(beta_credentials)
  warn "could not find app_store_connect_credentials to comment out"
  exit 2
end
File.write(
  File.join(dir, "comment-beta-credentials.Fastfile"),
  real.sub(beta_credentials, "\\1# app_store_connect_credentials")
)

File.write(
  File.join(dir, "comment-xcargs.Fastfile"),
  real.sub("lane :build do\n", "lane :build do\n    # No xcargs here.\n")
)

signing_style = '"signingStyle" => "manual",'
unless real.include?(signing_style)
  warn "could not find the signingStyle manual line"
  exit 2
end
File.write(
  File.join(dir, "hash-in-string.Fastfile"),
  real.sub(signing_style, '"lane_note" => "keep # token", "signingStyle" => "manual",')
)

constant_line = 'DEFAULT_APP_STORE_PROVISIONING_PROFILE = "CueGlass Mac App Store"'
unless real.include?(constant_line)
  warn "could not find DEFAULT_APP_STORE_PROVISIONING_PROFILE to empty"
  exit 2
end
File.write(
  File.join(dir, "empty-constant.Fastfile"),
  real.sub(constant_line, 'DEFAULT_APP_STORE_PROVISIONING_PROFILE = ""')
)

File.write(
  File.join(dir, "helper-nil.Fastfile"),
  real.sub(helper, "def app_store_provisioning_profile_name\n  nil\nend\n")
)
File.write(
  File.join(dir, "helper-comment.Fastfile"),
  real.sub(helper, "def app_store_provisioning_profile_name\n  nil # DEFAULT_APP_STORE_PROVISIONING_PROFILE\nend\n")
)
File.write(
  File.join(dir, "constant-trailing-comment.Fastfile"),
  real.sub(constant_line, "#{constant_line} # documented default")
)
RUBY
  if [[ "$rc" -ne 0 ]]; then
    fail "could not build the negative Fastfile copies under ${dir} (ruby exited ${rc})"
    return 1
  fi
}

# The mac build lane must export with manual signing and must not read the API key.
# Comments do not count. Reject missing, nil, and empty profile values, a deleted
# profile helper, a helper that does not reference the default profile constant,
# an empty default profile constant, an API key call on the build lane, commented-out
# export options, a commented-out profile entry, commented-out beta credentials,
# and the pre-change Fastfile. A comment that only names the default profile
# constant does not satisfy the helper. Accept a marker word inside a comment,
# a # inside a string literal, a trailing comment on the profile constant,
# a non-empty profile string, and the real Fastfile.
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
  for copy in nil-profile empty-profile no-helper api-key string-profile comment-export-options comment-profiles comment-beta-credentials comment-xcargs hash-in-string empty-constant helper-nil helper-comment constant-trailing-comment; do
    if cmp -s "$real" "$dir/${copy}.Fastfile"; then
      fail "could not build ${copy} — the copy matches the real Fastfile"
      return 1
    fi
  done
  reject_manual_signing_copy "$dir" "nil-profile" "$dir/nil-profile.Fastfile" "provisioningProfiles value for io.gamov.cueglass is nil"
  reject_manual_signing_copy "$dir" "empty-profile" "$dir/empty-profile.Fastfile" "provisioningProfiles value for io.gamov.cueglass is empty"
  reject_manual_signing_copy "$dir" "no-helper" "$dir/no-helper.Fastfile" "no top-level def app_store_provisioning_profile_name"
  reject_manual_signing_copy "$dir" "api-key" "$dir/api-key.Fastfile" "app_store_connect_api_key"
  accept_manual_signing_copy "$dir" "string-profile" "$dir/string-profile.Fastfile"
  reject_manual_signing_copy "$dir" "comment-export-options" "$dir/comment-export-options.Fastfile" "signingStyle"
  reject_manual_signing_copy "$dir" "comment-profiles" "$dir/comment-profiles.Fastfile" "provisioningProfiles"
  reject_manual_signing_copy "$dir" "comment-beta-credentials" "$dir/comment-beta-credentials.Fastfile" "beta"
  accept_manual_signing_copy "$dir" "comment-xcargs" "$dir/comment-xcargs.Fastfile"
  accept_manual_signing_copy "$dir" "hash-in-string" "$dir/hash-in-string.Fastfile"
  reject_manual_signing_copy "$dir" "empty-constant" "$dir/empty-constant.Fastfile" "DEFAULT_APP_STORE_PROVISIONING_PROFILE is empty"
  reject_manual_signing_copy "$dir" "helper-nil" "$dir/helper-nil.Fastfile" "app_store_provisioning_profile_name does not reference DEFAULT_APP_STORE_PROVISIONING_PROFILE"
  reject_manual_signing_copy "$dir" "helper-comment" "$dir/helper-comment.Fastfile" "app_store_provisioning_profile_name does not reference DEFAULT_APP_STORE_PROVISIONING_PROFILE"
  accept_manual_signing_copy "$dir" "constant-trailing-comment" "$dir/constant-trailing-comment.Fastfile"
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
  accept_manual_signing_copy "$dir" "real-fastfile" "$real"
}

# Exit 1 counts only when stderr names every expected key path.
# A missing or malformed plist exits 2 and must not satisfy a rejecting case.
reject_document_type_plist() {
  local dir="$1" label="$2" file="$3" reason err rc
  shift 3
  err="$dir/${label}.err"
  echo "check: ${label} (expect rejection naming: $(printf '%s; ' "$@"))"
  rc=0
  "$DOCUMENT_TYPE_CHECK" "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    fail "negative case '${label}' was accepted; the document type identifier check is broken"
    return 1
  fi
  if [[ "$rc" -ne 1 ]]; then
    fail "document type identifier check exited ${rc} on '${label}' — expected 1: $(<"$err")"
    return 1
  fi
  for reason in "$@"; do
    if ! grep -F -q -- "$reason" "$err"; then
      fail "negative case '${label}' exited 1 but stderr does not name '${reason}'"
      return 1
    fi
  done
  echo "ok: rejected ${label}"
}

accept_document_type_plist() {
  local dir="$1" label="$2" file="$3" err rc
  err="$dir/${label}.err"
  echo "check: ${label} (expect acceptance)"
  rc=0
  "$DOCUMENT_TYPE_CHECK" "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    fail "accept case '${label}' failed (exit ${rc}): $(<"$err")"
    return 1
  fi
  echo "ok: accepted ${label}"
}

# Rejects the historical placeholder Info.plist and single-path mutations of the
# current one (an imported legacy alias included); accepts the INFOPLIST_FILE the
# configuration reads and every committed Configuration plist.
check_document_type_identifiers() {
  local repo_root="$1" dir="$2" info_plist="$3" hist rc copy config_plist
  mkdir -p "$dir"
  hist="$dir/historical-87186a7.Info.plist"
  rc=0
  git show "${HISTORICAL_INFO_PLIST_COMMIT}:CueFlow/Resources/Info.plist" >"$hist" || rc=$?
  if [[ "$rc" -ne 0 || ! -s "$hist" ]]; then
    fail "commit ${HISTORICAL_INFO_PLIST_COMMIT} is not reachable from this worktree (git show exited ${rc}). Fetch that commit in this worktree and rerun. The historical Info.plist must be rejected, not skipped."
    return 1
  fi
  reject_document_type_plist "$dir" "historical-87186a7" "$hist" \
    "CFBundleDocumentTypes.0.LSItemContentTypes.0 is com.example.cueflow.script" \
    "UTExportedTypeDeclarations.0.UTTypeIdentifier is com.example.cueflow.script"

  copy="$dir/lsitem-only.Info.plist"
  cp "$info_plist" "$copy"
  plutil -replace CFBundleDocumentTypes.0.LSItemContentTypes.0 -string com.example.cueflow.script "$copy"
  reject_document_type_plist "$dir" "lsitem-only" "$copy" "CFBundleDocumentTypes.0.LSItemContentTypes.0"

  copy="$dir/exported-only.Info.plist"
  cp "$info_plist" "$copy"
  plutil -replace UTExportedTypeDeclarations.0.UTTypeIdentifier -string com.example.cueflow.script "$copy"
  reject_document_type_plist "$dir" "exported-only" "$copy" "UTExportedTypeDeclarations.0.UTTypeIdentifier"

  copy="$dir/imported-legacy-alias.Info.plist"
  cp "$info_plist" "$copy"
  plutil -insert UTImportedTypeDeclarations -json '[{"UTTypeIdentifier":"com.example.cueflow.script"}]' "$copy"
  reject_document_type_plist "$dir" "imported-legacy-alias" "$copy" "UTImportedTypeDeclarations.0.UTTypeIdentifier"

  copy="$dir/uppercase.Info.plist"
  cp "$info_plist" "$copy"
  plutil -replace UTExportedTypeDeclarations.0.UTTypeIdentifier -string COM.Example.CueFlow.Script "$copy"
  reject_document_type_plist "$dir" "uppercase" "$copy" "COM.Example.CueFlow.Script"

  copy="$dir/not-a-dictionary.Info.plist"
  echo '"com.example.cueflow.script"' >"$copy"
  rc=0
  "$DOCUMENT_TYPE_CHECK" "$copy" >"$dir/not-a-dictionary.out" 2>"$dir/not-a-dictionary.err" || rc=$?
  if [[ "$rc" -ne 2 ]]; then
    fail "document type identifier check exited ${rc} on a plist whose root is not a dictionary — expected 2"
    return 1
  fi
  echo "ok: not-a-dictionary exits 2"

  accept_document_type_plist "$dir" "infoplist-file" "$info_plist"
  while IFS= read -r config_plist; do
    accept_document_type_plist "$dir" "$(basename "$config_plist")" "$repo_root/$config_plist"
  done < <(git ls-files 'Configuration/*plist*')
}

# The built app must declare the renamed identifier for the editor document type
# and export it for the unchanged .cueflow extension, conforming to public.json.
check_built_document_type() {
  local dir="$1" plist="$2"
  accept_document_type_plist "$dir" "built-Info.plist" "$plist"
  expect_equal "LSItemContentTypes[0] of the CueGlass Script document type" \
    "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDocumentTypes:0:LSItemContentTypes:0' "$plist")" "$EXPECTED_DOCUMENT_TYPE"
  expect_equal "exported UTTypeIdentifier" \
    "$(/usr/libexec/PlistBuddy -c 'Print :UTExportedTypeDeclarations:0:UTTypeIdentifier' "$plist")" "$EXPECTED_DOCUMENT_TYPE"
  expect_equal "exported filename extension" \
    "$(/usr/libexec/PlistBuddy -c 'Print :UTExportedTypeDeclarations:0:UTTypeTagSpecification:public.filename-extension:0' "$plist")" "cueflow"
  expect_equal "exported type conformance" \
    "$(/usr/libexec/PlistBuddy -c 'Print :UTExportedTypeDeclarations:0:UTTypeConformsTo:0' "$plist")" "public.json"
  echo "ok: built app exports ${EXPECTED_DOCUMENT_TYPE} for .cueflow"
}

# Exit 1 counts only when stderr names every expected key path.
# A missing or malformed plist exits 2 and must not satisfy a rejecting case.
reject_document_rank_plist() {
  local dir="$1" label="$2" file="$3" reason err rc
  shift 3
  err="$dir/${label}.err"
  echo "check: ${label} (expect rejection naming: $(printf '%s; ' "$@"))"
  rc=0
  "$DOCUMENT_RANK_CHECK" "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    fail "negative case '${label}' was accepted; the document type rank check is broken"
    return 1
  fi
  if [[ "$rc" -ne 1 ]]; then
    fail "document type rank check exited ${rc} on '${label}' — expected 1: $(<"$err")"
    return 1
  fi
  for reason in "$@"; do
    if ! grep -F -q -- "$reason" "$err"; then
      fail "negative case '${label}' exited 1 but stderr does not name '${reason}'"
      return 1
    fi
  done
  echo "ok: rejected ${label}"
}

accept_document_rank_plist() {
  local dir="$1" label="$2" file="$3" err rc
  err="$dir/${label}.err"
  echo "check: ${label} (expect acceptance)"
  rc=0
  "$DOCUMENT_RANK_CHECK" "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    fail "accept case '${label}' failed (exit ${rc}): $(<"$err")"
    return 1
  fi
  echo "ok: accepted ${label}"
}

# Prints the complete string at a key path followed by "|", so a trailing newline in the
# value stays visible to expect_equal. Fails when the value is not a string.
exact_plist_string() {
  local file="$1" path="$2" kind out
  kind="$(plutil -type "$path" "$file")" || { fail "cannot read the type of $path in $file"; return 1; }
  [[ "$kind" == "string" ]] || { fail "$path in $file is a $kind, expected a string"; return 1; }
  out="$(plutil -extract "$path" raw -o - "$file" && printf x)" || { fail "cannot read $path in $file"; return 1; }
  out="${out%x}"
  printf '%s|' "${out%$'\n'}"
}

# Runs the rank checker with a plutil wrapper first on PATH. The wrapper makes
# `plutil -type KEYPATH` write a marker file, print "injected plutil read failure" and
# exit 70, and passes every other call to /usr/bin/plutil. The checker must exit 2 and name KEYPATH:
# a failed query is no verdict, never an absent key and never a pass.
reject_rank_tool_failure() {
  local dir="$1" label="$2" file="$3" key_path="$4" wrapper_dir err rc mark
  wrapper_dir="$dir/plutil-wrapper"
  mkdir -p "$wrapper_dir"
  cat >"$wrapper_dir/plutil" <<'WRAPPER'
#!/bin/bash
set -euo pipefail
if [[ "${1:-}" == "-type" && "${2:-}" == "$INJECT_PLUTIL_FAILURE_PATH" ]]; then
  : >"$INJECT_PLUTIL_FAILURE_MARK"
  echo "injected plutil read failure" >&2
  exit 70
fi
exec /usr/bin/plutil "$@"
WRAPPER
  chmod +x "$wrapper_dir/plutil"
  err="$dir/${label}.err"
  mark="$dir/${label}.injected"
  rm -f "$mark"
  echo "check: ${label} (expect exit 2 naming: ${key_path})"
  rc=0
  INJECT_PLUTIL_FAILURE_PATH="$key_path" INJECT_PLUTIL_FAILURE_MARK="$mark" PATH="$wrapper_dir:$PATH" \
    "$DOCUMENT_RANK_CHECK" "$file" >"$dir/${label}.out" 2>"$err" || rc=$?
  if [[ ! -e "$mark" ]]; then
    fail "tool-failure case '${label}' never called plutil -type ${key_path} (exit ${rc}) — the wrapper's key path no longer matches the checker"
    return 1
  fi
  if [[ "$rc" -ne 2 ]]; then
    fail "rank check exited ${rc} on '${label}' when plutil -type ${key_path} failed — expected 2: $(<"$err")"
    return 1
  fi
  if ! grep -F -q -- "ERROR: $file: plutil could not read the type of ${key_path}" "$err"; then
    fail "tool-failure case '${label}' exited 2 but stderr does not name ${key_path}"
    return 1
  fi
  echo "ok: ${label} exits 2"
}

# Writes a copy of a plist with one mutation applied; fails when the copy matches the original.
mutated_rank_copy() {
  local original="$1" copy="$2"
  shift 2
  cp "$original" "$copy"
  plutil "$@" "$copy" || { fail "could not apply plutil $* to ${copy}"; return 1; }
  if cmp -s "$original" "$copy"; then
    fail "could not build ${copy} — the copy matches ${original}"
    return 1
  fi
}

# The built app must rank its own type Owner and the plain text and RTF import
# Alternate, so it does not become the default app for every .txt and .rtf (ITMS-90788).
# Rejects the historical rankless Info.plist and a built copy with either rank removed
# or an unknown rank; accepts the built
# plist, the INFOPLIST_FILE the configuration reads and every committed Configuration plist.
check_built_document_type_ranks() {
  local repo_root="$1" dir="$2" plist="$3" info_plist="$4" copy config_plist rc hist
  mkdir -p "$dir"
  accept_document_rank_plist "$dir" "built-Info.plist-ranks" "$plist"
  expect_equal "CFBundleDocumentTypes[0] CFBundleTypeName" \
    "$(exact_plist_string "$plist" CFBundleDocumentTypes.0.CFBundleTypeName)" "CueGlass Script|"
  expect_equal "LSHandlerRank of the CueGlass Script document type" \
    "$(exact_plist_string "$plist" CFBundleDocumentTypes.0.LSHandlerRank)" "Owner|"
  expect_equal "CFBundleDocumentTypes[1] CFBundleTypeName" \
    "$(exact_plist_string "$plist" CFBundleDocumentTypes.1.CFBundleTypeName)" "Text Import|"
  expect_equal "LSHandlerRank of the Text Import document type" \
    "$(exact_plist_string "$plist" CFBundleDocumentTypes.1.LSHandlerRank)" "Alternate|"
  echo "ok: built app ranks CueGlass Script Owner and Text Import Alternate"

  hist="$dir/historical-d8bc97b.Info.plist"
  rc=0
  git show "${HISTORICAL_RANKLESS_INFO_PLIST_COMMIT}:CueFlow/Resources/Info.plist" >"$hist" || rc=$?
  if [[ "$rc" -ne 0 || ! -s "$hist" ]]; then
    fail "commit ${HISTORICAL_RANKLESS_INFO_PLIST_COMMIT} is not reachable from this worktree (git show exited ${rc}). Fetch that commit in this worktree and rerun. The historical rankless Info.plist must be rejected, not skipped."
    return 1
  fi
  reject_document_rank_plist "$dir" "historical-d8bc97b" "$hist" \
    "CFBundleDocumentTypes.0.LSHandlerRank is missing for 'CueGlass Script'" \
    "CFBundleDocumentTypes.1.LSHandlerRank is missing for 'Text Import'"

  copy="$dir/no-rank-script.Info.plist"
  mutated_rank_copy "$plist" "$copy" -remove CFBundleDocumentTypes.0.LSHandlerRank
  reject_document_rank_plist "$dir" "no-rank-script" "$copy" "CFBundleDocumentTypes.0.LSHandlerRank is missing for 'CueGlass Script'"

  copy="$dir/no-rank-import.Info.plist"
  mutated_rank_copy "$plist" "$copy" -remove CFBundleDocumentTypes.1.LSHandlerRank
  reject_document_rank_plist "$dir" "no-rank-import" "$copy" "CFBundleDocumentTypes.1.LSHandlerRank is missing for 'Text Import'"

  copy="$dir/unknown-rank.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -string Primary
  reject_document_rank_plist "$dir" "unknown-rank" "$copy" "CFBundleDocumentTypes.1.LSHandlerRank is 'Primary'"

  copy="$dir/multiline-rank.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -string $'Owner\nPrimary'
  reject_document_rank_plist "$dir" "multiline-rank" "$copy" "CFBundleDocumentTypes.1.LSHandlerRank is 'Owner"

  copy="$dir/trailing-newline-rank.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -string $'Alternate\n'
  reject_document_rank_plist "$dir" "trailing-newline-rank" "$copy" "CFBundleDocumentTypes.1.LSHandlerRank is 'Alternate"

  copy="$dir/dictionary-rank-string-value.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -json '{"Owner":"invalid"}'
  reject_document_rank_plist "$dir" "dictionary-rank-string-value" "$copy" "CFBundleDocumentTypes.1.LSHandlerRank is a dictionary"

  copy="$dir/dictionary-rank-bool-value.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -json '{"Alternate":false}'
  reject_document_rank_plist "$dir" "dictionary-rank-bool-value" "$copy" "CFBundleDocumentTypes.1.LSHandlerRank is a dictionary"

  copy="$dir/rank-owner.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -string Owner
  accept_document_rank_plist "$dir" "rank-owner" "$copy"
  copy="$dir/rank-default.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -string Default
  accept_document_rank_plist "$dir" "rank-default" "$copy"
  copy="$dir/rank-none.Info.plist"
  mutated_rank_copy "$plist" "$copy" -replace CFBundleDocumentTypes.1.LSHandlerRank -string None
  accept_document_rank_plist "$dir" "rank-none" "$copy"
  copy="$dir/no-document-types.Info.plist"
  mutated_rank_copy "$plist" "$copy" -remove CFBundleDocumentTypes
  accept_document_rank_plist "$dir" "no-document-types" "$copy"

  reject_rank_tool_failure "$dir" "plutil-fails-on-document-types" "$plist" CFBundleDocumentTypes
  reject_rank_tool_failure "$dir" "plutil-fails-on-rank" "$plist" CFBundleDocumentTypes.1.LSHandlerRank

  copy="$dir/rank-not-a-dictionary.Info.plist"
  echo '"Owner"' >"$copy"
  rc=0
  "$DOCUMENT_RANK_CHECK" "$copy" >"$dir/rank-not-a-dictionary.out" 2>"$dir/rank-not-a-dictionary.err" || rc=$?
  if [[ "$rc" -ne 2 ]]; then
    fail "document type rank check exited ${rc} on a plist whose root is not a dictionary — expected 2"
    return 1
  fi
  echo "ok: rank-not-a-dictionary exits 2"

  accept_document_rank_plist "$dir" "infoplist-file-ranks" "$info_plist"
  while IFS= read -r config_plist; do
    accept_document_rank_plist "$dir" "$(basename "$config_plist")-ranks" "$repo_root/$config_plist"
  done < <(git ls-files 'Configuration/*plist*')
}

check_icloud_configurations() {
  local repo_root="$1" plist="$2" entitlements="$3" config local_plist local_entitlements
  scripts/check-icloud-config.sh app-store "$plist" "$entitlements"
  for config in DebugLocal ReleaseLocal; do
    SETTINGS="$(xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration "$config" \
      -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/AppStore -showBuildSettings)"
    local_entitlements="$repo_root/$(setting CODE_SIGN_ENTITLEMENTS)"
    xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration "$config" \
      -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/AppStore \
      CODE_SIGNING_ALLOWED=NO build >/dev/null
    local_plist="$repo_root/.build/AppStore/Build/Products/$config/CueGlass.app/Contents/Info.plist"
    scripts/check-icloud-config.sh local "$local_plist" "$local_entitlements"
    scripts/test-icloud-config.sh "$plist" "$entitlements" "$local_plist" "$local_entitlements" \
      "$repo_root/.build/app-store-config-negative/icloud-$config"
  done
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
  expect_equal "CUEFLOW_ICLOUD_CONTAINER" "$(setting CUEFLOW_ICLOUD_CONTAINER)" "iCloud.io.gamov.cueglass"
  expect_equal "INFOPLIST_FILE" "$(setting INFOPLIST_FILE)" "Configuration/Info-AppStore.plist"
  entitlements="$repo_root/$(setting CODE_SIGN_ENTITLEMENTS)"
  check_entitlements "$entitlements"
  echo "ok: entitlements are exactly the six provisional keys"
  negative_cases "$repo_root/.build/app-store-config-negative" "$entitlements"
  check_fastfile_shared_values "$repo_root" "$repo_root/.build/app-store-config-negative"
  ruby "$repo_root/scripts/test-what-to-test.rb" || fail "What to Test guard cases failed"
  check_fastfile_manual_signing "$repo_root" "$repo_root/.build/app-store-config-negative"
  check_document_type_identifiers "$repo_root" "$repo_root/.build/app-store-config-negative" \
    "$repo_root/$(setting INFOPLIST_FILE)"

  xcodebuild -project CueFlow.xcodeproj -scheme CueFlow -configuration ReleaseAppStore \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/AppStore \
    CODE_SIGNING_ALLOWED=NO build >/dev/null
  products="$repo_root/.build/AppStore/Build/Products/ReleaseAppStore"
  app="$products/CueGlass.app"
  plist="$app/Contents/Info.plist"
  local privacy="$app/Contents/Resources/PrivacyInfo.xcprivacy"
  plutil -lint "$privacy" || { fail "Missing or malformed app privacy manifest"; return 1; }
  expect_equal "Packaged privacy declarations" \
    "$(plutil -convert xml1 -o - "$privacy")" \
    "$(plutil -convert xml1 -o - "$repo_root/CueFlow/Resources/PrivacyInfo.xcprivacy")"
  expect_equal "CFBundleIdentifier" "$(plutil -extract CFBundleIdentifier raw "$plist")" "$EXPECTED_BUNDLE_ID"
  expect_equal "LSApplicationCategoryType" "$(plutil -extract LSApplicationCategoryType raw "$plist")" "public.app-category.productivity"
  expect_equal "ITSAppUsesNonExemptEncryption" "$(plutil -extract ITSAppUsesNonExemptEncryption raw "$plist")" "false"
  plutil -extract NSMicrophoneUsageDescription raw "$plist" >/dev/null \
    || { fail "NSMicrophoneUsageDescription is missing from the built Info.plist"; return 1; }
  check_built_document_type "$repo_root/.build/app-store-config-negative" "$plist"
  check_built_document_type_ranks "$repo_root" "$repo_root/.build/app-store-config-negative" "$plist" \
    "$repo_root/$(setting INFOPLIST_FILE)"
  check_icloud_configurations "$repo_root" "$plist" "$entitlements"
  echo "PASS: ReleaseAppStore configuration (unsigned build; signing and App Store validation NOT RUN)"
}
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
